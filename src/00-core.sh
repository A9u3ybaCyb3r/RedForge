#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────
# RedForge — red team workstation installer for Kali/Parrot
#
# Usage: ./redforge [--dry-run] [--no-color]
#        ./redforge version | doctor | search <term>
#        ./redforge list
#        ./redforge install <category> [tool]
#        ./redforge install-all
#        ./redforge shell
#
# One tool for the whole post-install workflow: tool installs, new-VM
# setup, container engines, hostname/user identity (`identity`), and
# the Exegol-style zsh setup (`shell`).
# ─────────────────────────────────────────────────────────────────

set -uo pipefail
ORIG_ARGS=("$@")

VERSION="3.5.0"
# Display name — change this one line to rename the tool in every
# screen. Command examples follow the actual file name you run.
APP_NAME="RedForge"
APP_CMD="$(basename "${BASH_SOURCE[0]:-$0}")"

DRY_RUN=false
# Everything transferable (Windows binaries, downloaded scripts,
# cloned repos) lands under here, in Desktop for easy drag-and-drop
# access, organized into subfolders by use case (windows-bins,
# shells, windows-scripts, and a per-tool folder for anything cloned
# from git — see each install_<key> function for its exact subfolder).
TOOLS_DIR="${REDFORGE_TOOLS_DIR:-$HOME/Desktop/Tools}"

# Where `go install` really puts binaries: $GOBIN, else the first $GOPATH entry + /bin,
# else ~/go/bin. Asking go itself also honours `go env -w` settings.
go_bin_dir() {
  local gb="" gp=""
  if command -v go >/dev/null 2>&1; then gb="$(go env GOBIN 2>/dev/null)"; gp="$(go env GOPATH 2>/dev/null)"; fi
  [ -n "$gb" ] || gb="${GOBIN:-}"
  [ -n "$gp" ] || gp="${GOPATH:-$HOME/go}"
  echo "${gb:-${gp%%:*}/bin}"
}
GO_BIN="$(go_bin_dir)"
NIM_HOME="$HOME/.local/share/nim"
# Per-user install locations go on THIS process's PATH (appended, so system tools still win),
# so a tool installed a minute ago is found even before you open a new shell.
for _d in "$HOME/.local/bin" "$GO_BIN" "${CARGO_HOME:-$HOME/.cargo}/bin" "$HOME/.nimble/bin" "$NIM_HOME/current/bin"; do
  case ":$PATH:" in *":$_d:"*) ;; *) PATH="$PATH:$_d" ;; esac
done
export PATH; unset _d

# ── Colors ──────────────────────────────────────────────────────
GREEN=$'\033[38;5;78m'      # Forge palette: crimson brand, ember accents, warm secondary text
YELLOW=$'\033[1;38;5;221m'  # warnings
RED=$'\033[38;5;203m'       # errors (coral — always paired with ✘)
CYAN=$'\033[38;5;208m'      # ember orange (accent / prompts / section headings)
BRAND=$'\033[38;5;196m'     # forge red — logo, selected row
DIM=$'\033[38;5;223m'       # pale ember — secondary text, never grey
NC=$'\033[0m'

# Only emit ANSI color/formatting when stdout is a terminal. Piped or
# redirected output (e.g. tee'd into an engagement log) then stays
# clean, readable text instead of a mess of escape sequences.
# Also honour the NO_COLOR convention (https://no-color.org) and a
# --no-color flag (pre-scanned here because colors are set up before
# the main argument loop runs).
for _a in "$@"; do
  case "$_a" in
    --no-color) NO_COLOR=1 ;;
  esac
done
if [ ! -t 1 ] || [ -n "${NO_COLOR:-}" ] || [ "${TERM:-}" = "dumb" ]; then
  GREEN='' YELLOW='' RED='' CYAN='' BRAND='' DIM='' NC=''
fi
BOLD=$'\033[1m'
[ -z "$NC" ] && BOLD=''

# ── sudo shim ────────────────────────────────────────────────────
# Every privileged call in this file goes through `sudo`. This function:
#  - makes apt/apt-get/dpkg non-interactive (no debconf or needrestart
#    prompt can hang a run, and old config files are kept) and makes apt wait
#    up to 5 min for a busy dpkg lock instead of failing at once;
#  - when already root, just runs the command (no sudo binary needed).
# Flags (sudo -v, -n, -u …) go straight to the real sudo. It is exported so
# `bash -c '… sudo apt-get …'` steps get the same behaviour.
sudo() {
  case "${1:-}" in
    -*) command sudo "$@"; return ;;
    apt-get|apt)
      local c="$1"; shift
      set -- env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a "$c" \
        -o DPkg::Lock::Timeout=300 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@" ;;
    dpkg) set -- env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a "$@" ;;
  esac
  if [ "$(id -u)" -eq 0 ]; then "$@"; else command sudo "$@"; fi
}
export -f sudo

# ── run log ──────────────────────────────────────────────────────
# Created on the first real (non-dry-run) step: ~/redforge-logs/redforge-<time>.log.
# Every step's result and captured output goes in, plus every info/warn/error line.
RF_LOG=""
RUN_FAILED=()
rf_log_open() {
  [ -n "$RF_LOG" ] && return 0
  [ "$DRY_RUN" = true ] && return 0
  local d="$HOME/redforge-logs"
  mkdir -p "$d" 2>/dev/null || return 0
  RF_LOG="$d/redforge-$(date +%Y%m%d-%H%M%S).log"
  if ! printf '# RedForge %s — %s — %s\n' "$VERSION" "$(date -Is)" "$(distro_label 2>/dev/null)" > "$RF_LOG" 2>/dev/null; then RF_LOG=""; fi
}
rf_log() { [ -n "$RF_LOG" ] && printf '%s\n' "$*" >> "$RF_LOG"; return 0; }
rf_log_notice() { [ -n "$RF_LOG" ] && echo -e "${DIM}Log: ${RF_LOG}${NC}"; return 0; }

# Wait (up to 5 min) for another package manager to release the dpkg/apt locks —
# fresh VMs often have unattended-upgrades or PackageKit running at first boot.
apt_wait_lock() {
  [ "$DRY_RUN" = true ] && return 0
  command -v fuser >/dev/null 2>&1 || return 0
  local i=0 locks="/var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/lib/apt/lists/lock /var/cache/apt/archives/lock"
  while sudo fuser $locks >/dev/null 2>&1; do
    [ "$i" -eq 0 ] && warn "Another package manager (unattended-upgrades/PackageKit/apt) holds the lock — waiting up to 5 min…"
    i=$((i + 1))
    [ "$i" -gt 60 ] && { warn "Still locked after 5 min — continuing anyway."; return 1; }
    sleep 5
  done
  return 0
}

# Output vocabulary — one glyph per meaning, used everywhere:
#   ✔ done   ▲ warning   ✖ error   › step   ○ skipped   ━━ section
info()  { echo -e "  ${GREEN}✔${NC} $1"; rf_log "[+] $1"; }
warn()  { echo -e "  ${YELLOW}▲${NC} $1"; rf_log "[!] $1"; }
error() { echo -e "  ${RED}✖${NC} $1"; rf_log "[x] $1"; }
step()  { echo -e "${CYAN}${BOLD}›${NC} ${BOLD}$1${NC}"; rf_log "[*] $1"; }
skip()  { echo -e "  ${DIM}○ $1 — already installed${NC}"; }
note()  { echo -e "    ${DIM}$1${NC}"; }
# section <title>  — a full-width heading that separates the stages of a run
section() {
  local w; w="$(tput cols 2>/dev/null || echo 80)"; [ "$w" -gt 90 ] && w=90
  local rest=$(( w - ${#1} - 5 )); [ "$rest" -lt 3 ] && rest=3
  echo -e "\n${BRAND}${BOLD}━━ $1 $(printf '━%.0s' $(seq 1 "$rest"))${NC}"
  rf_log "== $1"
}
# kv <ok|warn|bad|info> <label> <detail>  — one aligned status row
kv() {
  local m
  case "$1" in ok) m="${GREEN}✔${NC}" ;; warn) m="${YELLOW}▲${NC}" ;; bad) m="${RED}✖${NC}" ;; *) m="${DIM}•${NC}" ;; esac
  printf '  %b %-14s %b\n' "$m" "$2" "$3"
}
fmt_dur() { local t="$1"; if [ "$t" -ge 60 ]; then echo "$((t / 60))m$((t % 60))s"; else echo "${t}s"; fi; }

# Rows for the renderer are \x1f-separated so descriptions can contain | or :
_US=$'\x1f'
tool_state_code() {
  local key="$1"
  if [ "$key" = "vm_guest_tools" ] && [ -z "$VIRT_TYPE" ]; then echo na
  elif [ -z "${TOOL_CHECK[$key]:-}" ]; then echo action
  elif [ "${TOOL_STATE[$key]:-}" = "1" ] || { [ -z "${TOOL_STATE[$key]:-}" ] && tool_is_installed "$key"; }; then echo installed
  else echo missing; fi
}
tool_version_plain() {
  case "$1" in
    impacket_stable) imp_ver_stable ;;
    impacket)        imp_ver_latest ;;
    remmina)         rdp_ver_remmina ;;
    xfreerdp3)       rdp_ver_xfreerdp3 ;;
  esac
}

# ── Distro detection — Kali and Parrot Security are both Debian-  ──
# ── based, so the same apt package names and commands apply to    ──
# ── both. Used for display and a compatibility warning, not to    ──
# ── branch logic — the underlying commands don't change.          ──
DISTRO_ID="unknown"
DISTRO_NAME="Unknown Linux"
DISTRO_VERSION=""
DISTRO_SUPPORTED=false   # true only on Kali or Parrot Security
detect_distro() {
  [ -f /etc/os-release ] || return 0
  # Read only the two fields we need, each in its own subshell, so
  # sourcing os-release doesn't leak its other variables (NAME,
  # VERSION, ID_LIKE, ANSI_COLOR, …) into this script's namespace where
  # they could silently clobber ours.
  # shellcheck disable=SC1091
  DISTRO_ID="$(. /etc/os-release 2>/dev/null; echo "${ID:-unknown}")"
  # shellcheck disable=SC1091
  DISTRO_NAME="$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Unknown}")"
  DISTRO_VERSION="$(. /etc/os-release 2>/dev/null; echo "${VERSION_ID:-}")"
  # Match on ID first; fall back to ID_LIKE/name so derivatives and
  # renamed images (e.g. "parrot-security") are still recognised.
  local like
  like="$(. /etc/os-release 2>/dev/null; echo "${ID_LIKE:-}")"
  case "$DISTRO_ID" in
    kali|parrot) DISTRO_SUPPORTED=true ;;
    *)
      case "${DISTRO_NAME,,} $like" in
        *kali*)   DISTRO_ID="kali";   DISTRO_SUPPORTED=true ;;
        *parrot*) DISTRO_ID="parrot"; DISTRO_SUPPORTED=true ;;
      esac ;;
  esac
}

distro_label() {
  case "$DISTRO_ID" in
    kali)   echo "Kali Linux${DISTRO_VERSION:+ $DISTRO_VERSION}" ;;
    parrot) echo "Parrot Security${DISTRO_VERSION:+ $DISTRO_VERSION}" ;;
    *)      echo "$DISTRO_NAME" ;;
  esac
}

# One-line verdict for the Kali/Parrot check, used by banner/dashboard/doctor.
distro_check_label() {
  if [ "$DISTRO_SUPPORTED" = true ]; then
    echo "✔ $(distro_label)"
  else
    echo "✘ $(distro_label) (not Kali/Parrot)"
  fi
}

# ── CPU architecture — prebuilt binaries are chosen per arch ────
# ARCH_DEB is Debian's name (amd64/arm64/armhf/i386); ARCH_UNAME is uname -m style.
# REDFORGE_ARCH=arm64 overrides detection (for testing the selection logic only).
ARCH_DEB="${REDFORGE_ARCH:-$(dpkg --print-architecture 2>/dev/null || echo amd64)}"
case "$ARCH_DEB" in
  amd64) ARCH_UNAME=x86_64 ;;
  arm64) ARCH_UNAME=aarch64 ;;
  armhf) ARCH_UNAME=armv7l ;;
  *)     ARCH_UNAME="$ARCH_DEB" ;;
esac
export ARCH_DEB ARCH_UNAME
# arch_need <Tool> <what to do instead> <arch>...  — returns 1 (after saying why) when this CPU isn't supported
arch_need() {
  local tool="$1" hint="$2" a; shift 2
  for a in "$@"; do [ "$a" = "$ARCH_DEB" ] && return 0; done
  skipn "$tool (no prebuilt $ARCH_DEB build — $hint)"
  return 1
}

# ── Bare-metal vs VM detection — feeds the 'optimize' category's   ──
# ── vm_guest_tools tool below. Detected once at dispatch time and  ──
# ── reused, rather than re-detecting inside that tool.             ──
VIRT_TYPE=""
detect_virt() {
  command -v systemd-detect-virt &>/dev/null || [ -n "${REDFORGE_VIRT:-}" ] || return 0
  local raw
  raw="${REDFORGE_VIRT:-$(systemd-detect-virt 2>/dev/null || true)}"
  [ "$raw" = "none" ] && return 0
  VIRT_TYPE="$raw"
}

virt_label() {
  case "$VIRT_TYPE" in
    "")                    echo "Bare Metal${HW_CHASSIS:+ ($HW_CHASSIS)}" ;;
    vmware)                echo "Virtual Machine (VMware)" ;;
    oracle|virtualbox)     echo "Virtual Machine (VirtualBox)" ;;
    kvm|qemu)               echo "Virtual Machine (QEMU/KVM)" ;;
    *)                      echo "Virtual Machine (${VIRT_TYPE})" ;;
  esac
}

# ── Container engine detection — Docker and/or Podman ───────────
# Reports, per engine: installed? version? usable right now? Also
# notes whether RedForge itself is running INSIDE a container.
# Never uses sudo and never hangs (every probe is time-limited).
DOCKER_IS_SHIM=false
ENGINE_DOCKER="not installed"
ENGINE_PODMAN="not installed"
IN_CONTAINER=""
detect_containers() {
  local v
  ENGINE_DOCKER="not installed"; ENGINE_PODMAN="not installed"; DOCKER_IS_SHIM=false; IN_CONTAINER=""; _ENGINE_STATUS_OK=""
  if command -v docker &>/dev/null; then
    v="$(timeout 5 docker --version 2>/dev/null)"
    if [[ "$v" == *[Pp]odman* ]]; then
      # 'docker' is really podman-docker (a shim) — don't report a second engine
      ENGINE_DOCKER="podman-docker shim (docker → podman)"
      DOCKER_IS_SHIM=true
    else
      v="$(sed -E 's/Docker version ([^,]+).*/\1/' <<<"$v")"
      ENGINE_DOCKER="${v:-installed}"
    fi
  fi
  if command -v podman &>/dev/null; then
    v="$(timeout 5 podman --version 2>/dev/null | awk '{print $NF}')"
    ENGINE_PODMAN="${v:-installed}"
  fi
  if [ -f /.dockerenv ]; then IN_CONTAINER="docker"
  elif [ -f /run/.containerenv ]; then IN_CONTAINER="podman"
  fi
}

# Adds "(running)", "(ready)", … to the labels. Kept apart from detect_containers because
# 'podman info' alone takes about a second: only the screens that show it call this.
_ENGINE_STATUS_OK=""
detect_container_status() {
  [ -n "$_ENGINE_STATUS_OK" ] && return 0
  _ENGINE_STATUS_OK=1
  if [ "$ENGINE_DOCKER" != "not installed" ] && [ "$DOCKER_IS_SHIM" != true ]; then
    if timeout 5 docker info &>/dev/null; then
      ENGINE_DOCKER+=" (running)"
    elif command -v systemctl &>/dev/null && systemctl is-active --quiet docker 2>/dev/null; then
      ENGINE_DOCKER+=" (running, no access: add user to 'docker' group)"
    else
      ENGINE_DOCKER+=" (daemon stopped)"
    fi
  fi
  if [ "$ENGINE_PODMAN" != "not installed" ]; then
    if timeout 10 podman info &>/dev/null; then
      ENGINE_PODMAN+=" (ready)"
    else
      ENGINE_PODMAN+=" (not working)"
    fi
  fi
}

# Short summary for the one-line header: "docker 26.1 · podman —"
container_summary() {
  local d p
  if [ "$DOCKER_IS_SHIM" = true ]; then d="docker (podman shim)"
  else case "$ENGINE_DOCKER" in "not installed") d="docker ✘" ;; *) d="docker ${ENGINE_DOCKER%% *}" ;; esac
  fi
  case "$ENGINE_PODMAN" in "not installed") p="podman ✘" ;; *) p="podman ${ENGINE_PODMAN%% *}" ;; esac
  echo "$d · $p"
}

banner() { banner_plain; }

# Big block-letter logo: RED in crimson, FORGE in fire tones (hot at the top, cooling down).
# Needs 70 columns; callers fall back to the one-line title on narrower terminals.
RF_LOGO_RED=(
'██████╗ ███████╗██████╗ '
'██╔══██╗██╔════╝██╔══██╗'
'██████╔╝█████╗  ██║  ██║'
'██╔══██╗██╔══╝  ██║  ██║'
'██║  ██║███████╗██████╔╝'
'╚═╝  ╚═╝╚══════╝╚═════╝ ')
RF_LOGO_FORGE=(
'███████╗ ██████╗ ██████╗  ██████╗ ███████╗'
'██╔════╝██╔═══██╗██╔══██╗██╔════╝ ██╔════╝'
'█████╗  ██║   ██║██████╔╝██║  ███╗█████╗  '
'██╔══╝  ██║   ██║██╔══██╗██║   ██║██╔══╝  '
'██║     ╚██████╔╝██║  ██║╚██████╔╝███████╗'
'╚═╝      ╚═════╝ ╚═╝  ╚═╝ ╚═════╝ ╚══════╝')
rf_logo_fits() { [ "$(tput cols 2>/dev/null || echo 80)" -ge 70 ] && [ -n "$NC" ]; }
rf_logo() {
  local i r=(196 196 160 160 124 88) f=(226 220 214 208 202 166)
  for i in 0 1 2 3 4 5; do
    printf '  \033[1;38;5;%sm%s\033[38;5;%sm%s\033[0m\n' "${r[$i]}" "${RF_LOGO_RED[$i]}" "${f[$i]}" "${RF_LOGO_FORGE[$i]}"
  done
}
banner_plain() {
  echo
  if rf_logo_fits; then
    rf_logo
    echo -e "  ${DIM}red team workstation forge${NC}  ${BOLD}v${VERSION}${NC}"
  else
    echo -e "${BRAND}${BOLD}  ▌ ${APP_NAME^^}${NC}  ${DIM}red team workstation forge${NC}  ${BOLD}v${VERSION}${NC}"
  fi
  echo -e "${DIM}  ──────────────────────────────────────────────────${NC}"
  if [ "$DISTRO_SUPPORTED" = true ]; then
    echo -e "  ${GREEN}✔${NC} $(distro_label) ${DIM}· $(virt_label)${NC}"
  else
    echo -e "  ${YELLOW}✘${NC} $(distro_label) ${YELLOW}— not Kali/Parrot; continuing since it's Debian-based, but some tools may be missing${NC}"
  fi
  echo -e "  ${DIM}containers: $(container_summary)${IN_CONTAINER:+ · running inside $IN_CONTAINER}${NC}"
  if [ "$DRY_RUN" = true ]; then
    echo -e "  ${YELLOW}● DRY RUN — no commands will actually execute${NC}"
  fi
  echo -e "  ${DIM}Tip: keep the OS current with ${NC}./${APP_CMD} upgrade${DIM} — tools with ${NC}./${APP_CMD} update"
  echo ""
}

# ── Spinner + run_step ──────────────────────────────────────────
spinner() {
  local pid="$1" msg="$2" log="${3:-}" t0=$SECONDS rc el
  # Non-interactive output (piped/redirected): no animation, one result line.
  if [ ! -t 1 ]; then
    wait "$pid"; rc=$?; el=$((SECONDS - t0))
    if [ "$rc" -eq 0 ]; then echo "  ${GREEN}✔${NC} ${msg} ${DIM}($(fmt_dur "$el"))${NC}"
    else echo "  ${RED}✖${NC} ${msg} — failed ${DIM}($(fmt_dur "$el"))${NC}"; fi
    return "$rc"
  fi
  local frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' i=0 w last="" room shown
  w="$(tput cols 2>/dev/null || echo 80)"
  tput civis 2>/dev/null || true
  while kill -0 "$pid" 2>/dev/null; do
    i=$(( (i + 1) % ${#frames} )); el=$((SECONDS - t0))
    # every half second, show the newest line the step printed (apt's "Unpacking …", git, pipx…)
    if [ -n "$log" ] && [ $((i % 5)) -eq 0 ] && [ -s "$log" ]; then
      last="$(tail -c 600 "$log" 2>/dev/null | tr '\r' '\n' | sed -e 's/\x1b\[[0-9;?]*[A-Za-z]//g' -e '/^[[:space:]]*$/d' | tail -n1)"
    fi
    room=$(( w - ${#msg} - 14 )); shown=""
    [ "$room" -gt 8 ] && [ -n "$last" ] && shown="  ${last:0:$room}"
    printf "\r\033[K  ${CYAN}%s${NC} %s ${DIM}%s%s${NC}" "${frames:$i:1}" "$msg" "$(fmt_dur "$el")" "$shown"
    sleep 0.1
  done
  tput cnorm 2>/dev/null || true
  wait "$pid"; rc=$?; el=$((SECONDS - t0))
  if [ $rc -eq 0 ]; then printf "\r\033[K  ${GREEN}✔${NC} %s ${DIM}(%s)${NC}\n" "$msg" "$(fmt_dur "$el")"
  else printf "\r\033[K  ${RED}✖${NC} %s — failed ${DIM}(%s)${NC}\n" "$msg" "$(fmt_dur "$el")"; fi
  return $rc
}

run_step() {
  local msg="$1"; shift
  local logfile
  logfile="$(mktemp)"
  ( "$@" > "$logfile" 2>&1 ) &
  local pid=$!
  spinner "$pid" "$msg" "$logfile"
  local rc=$?
  rf_log_open
  if [ $rc -ne 0 ]; then
    echo -e "    ${RED}┌─ output of the failed step (last 40 lines) ───────────${NC}"
    tail -n 40 "$logfile" | sed "s/^/    ${RED}│${NC} /"
    echo -e "    ${RED}└────────────────────────────────────────────────────────${NC}"
    RUN_FAILED+=("$msg")
    rf_log "[$(date +%T)] FAIL  $msg"; rf_log "$(cat "$logfile")"; rf_log "-----"
  else
    rf_log "[$(date +%T)] OK    $msg"; rf_log "$(tail -n 200 "$logfile")"
  fi
  rm -f "$logfile"
  return $rc
}

dry_or_run() {
  local desc="$1"; shift
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} ${desc}: $*"
  else
    run_step "$desc" "$@"
  fi
}

ensure_dir() {
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would create directory: $1"
  else
    mkdir -p "$1"
  fi
}

# ── Dependency helper — install-if-missing pattern for deps ──────
# Deliberately does NOT run 'apt-get update' automatically — that's
# on you to run yourself (see the reminder in the banner). Running it
# silently before every install hides how often it's actually
# happening and can surprise you with unexpected package changes.
check_tool() {
  local cmd="$1" pkg="$2"
  command -v "$cmd" &>/dev/null && return 0
  warn "'${cmd}' not found — installing '${pkg}'"
  apt_install "$pkg"
}

# Package-database check for things that aren't a command on PATH
# (zsh-autosuggestions/zsh-syntax-highlighting install files under
# /usr/share, not a binary) — used by preflight_shell below.
check_pkg() {
  local pkg="$1"
  is_installed_apt "$pkg" && return 0
  warn "Package '${pkg}' not installed — installing"
  apt_install "$pkg"
}

# ── apt install with repo-availability preflight ─────────────────
# Kali and Parrot are both Debian-based and share apt's command
# syntax, but NOT their repo contents: Kali's team packages a large
# amount of offensive tooling that simply isn't in Parrot's repos. A
# blind 'apt-get install <pkg>' for a package Parrot doesn't carry dies
# with a cryptic "E: Unable to locate package" buried inside a failed
# run_step log — and during install-all it just looks like a random
# failure. These helpers check the package is actually available first
# (same apt-cache probe the bloodhound installer already uses), and if
# it isn't, print a clear, actionable message — what's missing and
# where to get it by hand — then return non-zero so the rest of a run
# keeps going. This keys off real package availability, not DISTRO_ID,
# so it does the right thing on Parrot, Kali, or any Debian derivative
# without branching on the distro name.
apt_available() { apt-cache show "$1" &>/dev/null; }

# apt_install <pkg> [manual-install hint]
apt_install() {
  local pkg="$1" hint="${2:-}"
  if ! apt_available "$pkg"; then
    warn "'${pkg}' isn't in this distro's apt repos (common on Parrot — Kali ships many tools Parrot doesn't)."
    [ -n "$hint" ] && echo -e "      ${DIM}↳ install manually: ${hint}${NC}"
    return 1
  fi
  dry_or_run "Installing ${pkg}" sudo apt-get install -y -qq "$pkg"
}

# apt_install_multi <pkg>...  — for a set of packages that form one
# logical unit (e.g. guest-tools + its utils). Installs whichever are
# available, names any that aren't, and only fails if none are.
apt_install_multi() {
  local p present=() missing=()
  for p in "$@"; do
    if apt_available "$p"; then present+=("$p"); else missing+=("$p"); fi
  done
  if [ "${#present[@]}" -eq 0 ]; then
    warn "None of [$*] are in this distro's apt repos (common on Parrot)."
    return 1
  fi
  [ "${#missing[@]}" -gt 0 ] && warn "Not in this distro's repos, skipping: ${missing[*]}"
  dry_or_run "Installing ${present[*]}" sudo apt-get install -y -qq "${present[@]}"
}

# Ensure Python's venv support (the python3-venv package) before any
# 'python3 -m venv' — a stripped Parrot install can lack it, and without
# it venv creation dies with "ensurepip is not available". Memoized so a
# run that builds several venvs only checks once. No-op where it's
# already present, which it is by default on Kali and Parrot.
ensure_py_venv() {
  [ -n "${_PYVENV_OK:-}" ] && return 0
  check_pkg python3-venv
  _PYVENV_OK=1
}

# ── Sudo credential caching ─────────────────────────────────────
# Installs run inside a background spinner (run_step) with stdout/
# stderr redirected to a log file, so a sudo password prompt fired
# mid-install is invisible — the spinner just appears to hang while
# sudo silently waits on the terminal. To avoid that, cache
# credentials up front (visibly, outside the spinner) the first time
# any install runs, then keep the timestamp warm in the background so
# a long 'install-all' doesn't get re-prompted invisibly 15 minutes
# in. No-op under --dry-run, as root, or if sudo isn't present.
_SUDO_OK=""
_SUDO_KEEPALIVE_PID=""
ensure_sudo() {
  [ "$DRY_RUN" = true ] && return 0
  [ -n "$_SUDO_OK" ] && return 0
  if [ "$(id -u)" -eq 0 ] || [ -z "$(type -P sudo)" ]; then
    _SUDO_OK=1
    return 0
  fi
  # Passwordless sudo already works: nothing to cache. (sudo -v would still ask for a password
  # when the user also matches a normal rule such as the default %sudo line — sudoers verifypw=all.)
  if sudo -n true 2>/dev/null; then _SUDO_OK=1; return 0; fi
  step "Caching sudo credentials up front (some installs need root, and the prompt is hidden once the spinner starts)..."
  if sudo -v; then
    _SUDO_OK=1
    # Refresh the sudo timestamp every 50s until this script exits,
    # so backgrounded sudo steps in a long run never re-prompt.
    ( while true; do sleep 50; kill -0 "$$" 2>/dev/null || exit 0; sudo -n true 2>/dev/null; done ) &
    _SUDO_KEEPALIVE_PID=$!
  else
    warn "sudo not validated — steps that need root may fail (you may still be prompted invisibly if one does)."
  fi
}
_sudo_cleanup() {
  # Restore the cursor in case we were interrupted mid-spinner — the
  # spinner hides it with 'tput civis' and only brings it back on a
  # normal finish, so a Ctrl-C otherwise leaves the terminal cursorless.
  # Only when stdout is a terminal: tput emits the escape regardless, so
  # an unguarded call would leak it into piped/redirected output.
  [ -t 1 ] && { tput cnorm 2>/dev/null || true; }
  [ -n "$_SUDO_KEEPALIVE_PID" ] && kill "$_SUDO_KEEPALIVE_PID" 2>/dev/null
  return 0
}

# ── "Already installed?" checks — one per install method ──────────
# These check the ACTUAL TOOL a user picks from the menu, not its
# dependencies. Pick whichever matches how the tool in question gets
# installed:
#   is_installed_apt <package>    dpkg's package database
#   is_installed_pipx <package>   pipx's package list
#   is_installed_cmd <command>    anything already on $PATH
#   is_installed_file <path>      a specific file/binary/directory exists
# "dpkg -s" also succeeds for a removed package whose config files are still there
is_installed_apt()  { [ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }
is_installed_pipx() {
  # pipx prints PEP 503-normalized package names (lowercase, with runs
  # of -, _ and . collapsed to a single -). Normalize the query the same
  # way and compare case-insensitively, so a TOOL_CHECK like
  # pipx:ASRepCatcher or pipx:SOAPy still matches pipx's own
  # 'asrepcatcher' / 'soapy' output.
  #
  # Capture the list in its own command substitution BEFORE grepping.
  # 'pipx list' exits non-zero whenever any installed venv is broken
  # (e.g. orphaned by a Python minor-version upgrade — common on rolling
  # Kali/Parrot), and with 'set -o pipefail' a one-pipeline
  # 'pipx ... | grep' would then return that non-zero even on a match,
  # turning every pipx-only check into a false negative. Splitting it
  # out makes the function's result purely the match below.
  local want="${1,,}"
  want="${want//[._]/-}"; while [[ "$want" == *--* ]]; do want="${want//--/-}"; done
  pipx_cache_load
  [[ $'\n'"$_PIPX_SHORT"$'\n' == *$'\n'"$want"$'\n'* ]]
}
# A cache filled inside $(…) is lost with that subshell, so loops that print badges call this first.
pipx_cache_load() {
  if [ -z "${_PIPX_SHORT_OK:-}" ]; then
    _PIPX_SHORT="$(pipx list --short 2>/dev/null | awk '{print $1}' | tr '[:upper:]' '[:lower:]' | sed -E 's/[._-]+/-/g')"
    _PIPX_SHORT_OK=1
  fi
}
# `pipx list` is slow, so its result is cached per run; call this after anything that installs/removes a pipx tool.
pipx_cache_clear() { _PIPX_SHORT_OK=""; _PIPX_SHORT=""; _PIPX_LOADED=""; }
is_installed_cmd()  { command -v "$1" &>/dev/null; }
is_installed_file() { [ -e "$1" ]; }

# ── Pre-flight status — "is this tool already installed?", answerable
# ── WITHOUT running its installer. Each install_<key> function still
# ── does its own guard-clause check right before it acts (that's the
# ── one that's actually enforced); TOOL_CHECK/tool_is_installed() is a
# ── read-only mirror of those same checks, declared once per tool next
# ── to its TOOL_DESC entry, used to show status in menus/listings
# ── and pre-flight summaries before you commit to installing anything.
#
# Spec format: one or more space-separated "<kind>:<value>" checks,
# OR'd together (first match wins) — e.g. "pipx:penelope cmd:penelope"
# for a tool installable two different ways. kind is one of
# apt/pipx/cmd/file (dispatches to the matching is_installed_* above)
# or func (calls a named check_installed_<key> function directly, for
# tools whose "installed" state can't be expressed as a single static
# check — see check_installed_bloodhound/check_installed_vm_guest_tools).
declare -A TOOL_CHECK

tool_is_installed() {
  local key="$1"
  local spec="${TOOL_CHECK[$key]:-}"
  [ -z "$spec" ] && return 1
  local part kind val
  for part in $spec; do
    kind="${part%%:*}"
    val="${part#*:}"
    case "$kind" in
      apt)  is_installed_apt "$val" && return 0 ;;
      pipx) is_installed_pipx "$val" && return 0 ;;
      cmd)  is_installed_cmd "$val" && return 0 ;;
      file) is_installed_file "$val" && return 0 ;;
      func) "$val" && return 0 ;;
    esac
  done
  return 1
}

# One-line colored status tag shown next to a tool in listings/menus.
# Special-cases the handful of tools with no real "installed" concept:
# system_update/disable_power_mgmt are one-shot actions, not
# installs (no TOOL_CHECK entry at all); vm_guest_tools has nothing to
# check on bare metal (VIRT_TYPE empty) even though it does have an
# entry, since there's no hypervisor package to look for.
# Cached install state (1/0 per tool key), filled by scan_tool_counts
# and refreshed per-tool after an install — so menus never re-scan.
declare -A TOOL_STATE=()
tool_status_badge() {
  local key="$1"
  if [ "$key" = "vm_guest_tools" ] && [ -z "$VIRT_TYPE" ]; then
    echo -e "${DIM}(n/a — bare metal)${NC}"
  elif [ -z "${TOOL_CHECK[$key]:-}" ]; then
    echo -e "${DIM}(action)${NC}"
  elif [ "${TOOL_STATE[$key]:-}" = "1" ] || { [ -z "${TOOL_STATE[$key]:-}" ] && tool_is_installed "$key"; }; then
    echo -e "${GREEN}✓ installed${NC}$(tool_version_suffix "$key")"
  else
    echo -e "${DIM}○ not installed${NC}"
  fi
}

# "<installed> <total>" for one category — feeds category_menu()'s
# header/confirm prompt and main_menu()'s per-category counts.
category_status_counts() {
  local cat="$1"
  local total=0 installed=0 key
  for key in ${CATEGORY_TOOLS[$cat]}; do
    total=$((total + 1))
    tool_is_installed "$key" && installed=$((installed + 1))
  done
  echo "$installed $total"
}

# Same, but across every category — feeds install_everything()'s
# pre-flight summary and the "Install EVERYTHING" confirm prompt.
all_status_counts() {
  local total=0 installed=0 cat key
  for cat in "${CATEGORY_KEYS[@]}"; do
    for key in ${CATEGORY_TOOLS[$cat]}; do
      total=$((total + 1))
      tool_is_installed "$key" && installed=$((installed + 1))
    done
  done
  echo "$installed $total"
}

# ── Batch run summary ────────────────────────────────────────────
# A category/everything install can scroll a lot of output past you, so
# the handful of failures are easy to miss. These collect each tool's
# outcome during a batch run and print a tally (naming what failed) at
# the end. Outcome can't be read from the install functions' return
# codes — most end on an `info` line that returns 0 even if a mid-step
# download failed — so we classify by comparing the tool's
# installed-state before vs. after (the same TOOL_CHECK the badges use).
_SUMMARY_ACTIVE=""
_SUMMARY_INSTALLED=()
_SUMMARY_SKIPPED=()
_SUMMARY_FAILED=()
_SUMMARY_ACTION=()
_SUMMARY_PLANNED=()
summary_reset() {
  _SUMMARY_INSTALLED=() _SUMMARY_SKIPPED=() _SUMMARY_FAILED=() _SUMMARY_ACTION=() _SUMMARY_PLANNED=()
}

# summary_record <key> <had_check:0|1> <was_installed:0|1> <rc>
summary_record() {
  local key="$1" had_check="$2" was_installed="$3" rc="$4"
  local name="${TOOL_NAME[$key]}"

  # vm_guest_tools on bare metal is a deliberate no-op, not a failure.
  if [ "$key" = "vm_guest_tools" ] && [ -z "$VIRT_TYPE" ]; then
    _SUMMARY_ACTION+=("$name (n/a — bare metal)"); return
  fi

  if [ "$DRY_RUN" = true ]; then
    # Nothing actually installs under --dry-run: report what would run.
    if [ "$had_check" -eq 1 ] && [ "$was_installed" -eq 1 ]; then
      _SUMMARY_SKIPPED+=("$name")
    else
      _SUMMARY_PLANNED+=("$name")
    fi
    return
  fi

  if [ "$had_check" -eq 1 ] && [ "$was_installed" -eq 1 ]; then
    _SUMMARY_SKIPPED+=("$name"); return
  fi
  if [ "$had_check" -eq 0 ]; then
    # One-shot action with no "installed" concept (system_update,
    # disable_power_mgmt): go by the return code.
    if [ "$rc" -eq 0 ]; then _SUMMARY_ACTION+=("$name"); else _SUMMARY_FAILED+=("$name"); fi
    return
  fi
  # Had a real check and wasn't installed before — did it land?
  if tool_is_installed "$key"; then
    _SUMMARY_INSTALLED+=("$name")
  else
    _SUMMARY_FAILED+=("$name")
  fi
}

# Call before a multi-step run so every tool install is tallied for run_report.
report_begin() { RUN_FAILED=(); _SUMMARY_ACTIVE=1; summary_reset; }

# Report for multi-step runs (newvm, fix-missing, my-toolset): tool counts,
# any failed steps, and the log path. Returns 1 if anything failed.
run_report() {
  local rc=0 f
  if [ $(( ${#_SUMMARY_INSTALLED[@]} + ${#_SUMMARY_SKIPPED[@]} + ${#_SUMMARY_FAILED[@]} + ${#_SUMMARY_ACTION[@]} + ${#_SUMMARY_PLANNED[@]} )) -gt 0 ]; then
    print_summary
  fi
  if [ "${#RUN_FAILED[@]}" -gt 0 ]; then
    rc=1
    warn "${#RUN_FAILED[@]} step(s) failed:"
    for f in "${RUN_FAILED[@]}"; do echo -e "      ${RED}•${NC} $f"; done
  fi
  [ "${#_SUMMARY_FAILED[@]}" -gt 0 ] && rc=1
  if [ -n "$RF_LOG" ]; then
    info "Full log (every step + captured output): $RF_LOG"
  fi
  _SUMMARY_ACTIVE=""
  pins_report_unverified
  [ "$rc" -eq 1 ] && echo -e "  ${DIM}Re-running is safe — finished items are skipped, so it only retries what failed.${NC}"
  return $rc
}

print_summary() {
  local line="────────────────────────────────────────────────────"
  echo ""
  echo -e "${CYAN}${line}${NC}"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${CYAN}Dry-run summary${NC}  ${DIM}(nothing was actually installed)${NC}"
    echo -e "  ${GREEN}▸ Would install:${NC}            ${#_SUMMARY_PLANNED[@]}"
    echo -e "  ${DIM}= Already present (skip):${NC}   ${#_SUMMARY_SKIPPED[@]}"
    echo -e "${CYAN}${line}${NC}"
    return 0
  fi
  echo -e "${CYAN}Summary${NC}"
  echo -e "  ${GREEN}✓ Installed:${NC}                 ${#_SUMMARY_INSTALLED[@]}"
  echo -e "  ${DIM}= Skipped (already present):${NC} ${#_SUMMARY_SKIPPED[@]}"
  [ "${#_SUMMARY_ACTION[@]}" -gt 0 ] && echo -e "  ${CYAN}⚙ Actions run:${NC}              ${#_SUMMARY_ACTION[@]}"
  echo -e "  ${RED}✗ Failed:${NC}                    ${#_SUMMARY_FAILED[@]}"
  if [ "${#_SUMMARY_FAILED[@]}" -gt 0 ]; then
    local f
    for f in "${_SUMMARY_FAILED[@]}"; do
      echo -e "      ${RED}•${NC} $f"
    done
    echo -e "  ${DIM}Scroll up for each failure's captured output; retry just these with: ./${APP_CMD} retry-failed${NC}"
  fi
  echo -e "${CYAN}${line}${NC}"
  return 0
}

