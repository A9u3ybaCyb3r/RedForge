# RedForge (formerly pentestkit) — full code walkthrough

Personal reference notes: the complete source of `~/Desktop/RedForge/redforge`,
broken into sections in file order, each block of real code followed by a
plain-English explanation of what it does and why. Pairs with `README.md`
(usage-focused) — this file is the "read the code" version.

> **Note:** sections 1–10 quote the original v1 source (when it was called
> `pentestkit`), with command examples updated to `./redforge`. The structure,
> function names and flow still apply, but the file has grown (v3 is ~4,700
> lines). **Section 11** covers everything added since — start there for the
> current behaviour.

## Table of contents

1. [Header & configuration](#1-header--configuration)
2. [Distro & virtualization detection](#2-distro--virtualization-detection)
3. [Banner](#3-banner)
4. [Execution helpers — spinner, run_step, dry_or_run, ensure_dir](#4-execution-helpers)
5. [Dependency helpers — check_tool, check_pkg](#5-dependency-helpers)
6. [Install-state checking system](#6-install-state-checking-system)
7. [Tool definitions — the four install patterns](#7-tool-definitions--the-four-install-patterns)
8. [Tool install functions, by category](#8-tool-install-functions-by-category)
9. [Shell setup — Exegol-style zsh](#9-shell-setup--exegol-style-zsh)
10. [Menu / dispatch](#10-menu--dispatch)
11. [What v3 added (RedForge)](#11-what-v3-added-redforge)

---

## 1. Header & configuration

```bash
#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────
# pentestkit — interactive red team tool installer for Kali/Parrot
#
# Usage: ./redforge [--dry-run]
#        ./redforge list
#        ./redforge install <category> [tool]
#        ./redforge install-all
#        ./redforge shell
#
# Companion to `pimpmypentest` (hostname/user identity setup) — that
# stays a separate script on purpose, since identity setup is a
# one-time flow. The `shell` command here is a self-contained copy of
# pimpmypentest's Exegol-style zsh setup: it writes the exact same
# managed ~/.zshrc blocks, so running it from either script is
# interchangeable and safe to re-run.
# ─────────────────────────────────────────────────────────────────

set -uo pipefail

DRY_RUN=false
TOOLS_DIR="$HOME/Desktop/Tools"

# ── Colors ──────────────────────────────────────────────────────
GREEN=$'\033[0;32m'
YELLOW=$'\033[1;33m'
RED=$'\033[0;31m'
CYAN=$'\033[0;36m'
MAGENTA=$'\033[0;35m'
DIM=$'\033[2m'
NC=$'\033[0m'

info()  { echo -e "${GREEN}[+]${NC} $1"; }
warn()  { echo -e "${YELLOW}[!]${NC} $1"; }
error() { echo -e "${RED}[x]${NC} $1"; }
step()  { echo -e "${CYAN}[*]${NC} $1"; }
skip()  { echo -e "${DIM}[=]${NC} $1 — already installed, skipping"; }
```

**What it does:**

- `set -uo pipefail` — two of the three "strict mode" flags. `-u` makes
  referencing an unset variable a hard error; `pipefail` makes a pipeline
  (`a | b`) fail if *any* stage fails, not just the last one. Notably `-e`
  (exit on any error) is **not** set — the script is built to survive
  individual tool-install failures and keep going to the next tool, so `-e`
  would work against that design.
- `TOOLS_DIR="$HOME/Desktop/Tools"` — the single place everything
  downloaded/cloned goes, so it's easy to find and drag off the VM later.
- The color variables are raw ANSI escape codes assigned via `$'...'`
  (bash's ANSI-C quoting, so `\033` becomes an actual ESC byte, not literal
  text).
- `info/warn/error/step/skip` are the five logging primitives every other
  function in the script calls instead of raw `echo` — one consistent
  color/symbol per message class (`[+]` green success, `[!]` yellow
  warning, `[x]` red error, `[*]` cyan in-progress, `[=]` dim "already
  done").

---

## 2. Distro & virtualization detection

```bash
DISTRO_ID="unknown"
DISTRO_NAME="Unknown Linux"
detect_distro() {
  if [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    source /etc/os-release
    DISTRO_ID="${ID:-unknown}"
    DISTRO_NAME="${PRETTY_NAME:-Unknown}"
  fi
}

distro_label() {
  case "$DISTRO_ID" in
    kali)   echo "Kali Linux" ;;
    parrot) echo "Parrot Security" ;;
    *)      echo "$DISTRO_NAME" ;;
  esac
}

VIRT_TYPE=""
detect_virt() {
  command -v systemd-detect-virt &>/dev/null || return 0
  local raw
  raw="$(systemd-detect-virt 2>/dev/null || true)"
  [ "$raw" = "none" ] && return 0
  VIRT_TYPE="$raw"
}

virt_label() {
  case "$VIRT_TYPE" in
    "")                    echo "Bare Metal" ;;
    vmware)                echo "Virtual Machine (VMware)" ;;
    oracle|virtualbox)     echo "Virtual Machine (VirtualBox)" ;;
    kvm|qemu)               echo "Virtual Machine (QEMU/KVM)" ;;
    *)                      echo "Virtual Machine (${VIRT_TYPE})" ;;
  esac
}
```

**What it does:**

- `detect_distro` sources `/etc/os-release` (the standard Linux distro-info
  file) directly into the shell, which is what actually defines `$ID` and
  `$PRETTY_NAME` — those aren't RedForge's own variables, they come
  straight from that file. **Note from personal testing:** on Parrot
  Security, `$ID` is actually `debian`, not `parrot` (Parrot's
  `/etc/os-release` identifies as Debian-based rather than as itself) — so
  `distro_label()`'s `parrot)` case rarely actually matches in practice on
  a real Parrot box; it falls through to the `*)` case and just prints
  `$DISTRO_NAME` (`"Parrot Security 7.2 (echo)"`), which still displays
  correctly, it just isn't going through the intended branch.
- Distro detection is **cosmetic only** — the only place `$DISTRO_ID` is
  ever checked again is the banner's compatibility-warning line (section
  3). It never branches which commands run.
- `detect_virt` shells out to `systemd-detect-virt`, a systemd utility that
  identifies the hypervisor a VM is running under (or reports `none` on
  bare metal). Its result feeds `install_vm_guest_tools` later (section 8)
  so the right guest-additions package gets picked automatically.
  An empty `VIRT_TYPE` means bare metal, which now has its own hardware
  setup path instead of being ignored (see "Bare-metal support" in section 11).

---

## 3. Banner

```bash
banner() {
  echo -e "${RED}"
  cat << 'EOF'
 ___         _          _   _  ___ _
| _ \___ _ _| |_ ___ __| |_| |/ (_) |_
|  _/ -_) ' \  _/ -_|_-<  _| ' <| |  _|
|_| \___|_||_\__\___/__/\__|_|\_\_|\__|
EOF
  echo -e "${NC}${DIM}          Categorized red team tool installer${NC}"
  echo -e "${DIM}          Detected: $(distro_label) | $(virt_label)${NC}"
  echo -e "${YELLOW}          Run 'sudo apt update && sudo apt upgrade' yourself first — this script won't.${NC}"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${YELLOW}          [DRY RUN — no commands will actually execute]${NC}"
  fi
  if [[ "$DISTRO_ID" != "kali" && "$DISTRO_ID" != "parrot" ]]; then
    echo -e "${YELLOW}          Detected '$DISTRO_NAME' — this script targets Kali/Parrot. Continuing anyway since it's Debian-based.${NC}"
  fi
  echo ""
}
```

**What it does:** prints the ASCII-art header shown at the top of every
command. It's purely informational — it never blocks execution, even when
the distro check doesn't match `kali`/`parrot` (which, per the note above,
is actually the common case on Parrot).

---

## 4. Execution helpers

```bash
spinner() {
  local pid="$1" msg="$2"
  local frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
  local i=0
  tput civis 2>/dev/null || true
  while kill -0 "$pid" 2>/dev/null; do
    i=$(( (i + 1) % ${#frames} ))
    printf "\r${CYAN}[%s]${NC} %s" "${frames:$i:1}" "$msg"
    sleep 0.1
  done
  tput cnorm 2>/dev/null || true
  wait "$pid"
  local rc=$?
  if [ $rc -eq 0 ]; then
    printf "\r${GREEN}[+]${NC} %s — done      \n" "$msg"
  else
    printf "\r${RED}[x]${NC} %s — failed     \n" "$msg"
  fi
  return $rc
}

run_step() {
  local msg="$1"; shift
  local logfile
  logfile="$(mktemp)"
  ( "$@" > "$logfile" 2>&1 ) &
  local pid=$!
  spinner "$pid" "$msg"
  local rc=$?
  if [ $rc -ne 0 ]; then
    echo -e "${RED}--- output from failed step ---${NC}"
    cat "$logfile"
    echo -e "${RED}-------------------------------${NC}"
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
```

**What it does — this is the backbone every `install_<tool>` function is
built on:**

- `run_step "message" cmd args...` runs `cmd args...` in the **background**
  (`( ... ) &`), captures all its stdout/stderr into a temp logfile, and
  hands the PID to `spinner`, which animates a Braille spinner next to
  `message` for as long as that PID is alive, then reprints the line as
  green "done" or red "failed" once it exits. On failure, it dumps the
  captured log so you see exactly what went wrong. This is why a failed
  install doesn't just silently vanish — you always get the real
  `apt`/`pip`/`git` error output.
- `dry_or_run` is the gate almost every install function calls instead of
  running commands directly: in dry-run mode it just *prints* the command
  it would have run; otherwise it hands off to `run_step`. This single
  choke point is what makes `--dry-run` work uniformly across the whole
  script without every tool function needing its own dry-run branch.
- `ensure_dir` is the dry-run-aware equivalent of `mkdir -p`.

---

## 5. Dependency helpers

```bash
check_tool() {
  local cmd="$1" pkg="$2"
  command -v "$cmd" &>/dev/null && return 0
  warn "'${cmd}' not found — installing '${pkg}'"
  dry_or_run "Installing ${pkg}" sudo apt-get install -y -qq "$pkg"
}

check_pkg() {
  local pkg="$1"
  dpkg -s "$pkg" &>/dev/null && return 0
  warn "Package '${pkg}' not installed — installing"
  dry_or_run "Installing ${pkg}" sudo apt-get install -y -qq "$pkg"
}
```

**What it does:** these install a *dependency* a tool needs before it can
install itself — not the tool being requested. `check_tool cmd pkg` checks
whether `cmd` is on `$PATH` (e.g. `pipx`, `git`, `go`, `docker`) and, if
not, apt-installs `pkg`. `check_pkg pkg` is the same idea for things that
install files rather than a command (e.g. `zsh-autosuggestions` puts a
`.zsh` file under `/usr/share/`, nothing on `$PATH` to check), so it checks
the apt/dpkg package database directly instead. By design, neither one ever
runs `apt-get update` on its own — see the banner's reminder in section 3.

---

## 6. Install-state checking system

```bash
is_installed_apt()  { dpkg -s "$1" &>/dev/null; }
is_installed_pipx() { pipx list --short 2>/dev/null | awk '{print $1}' | grep -qx "$1"; }
is_installed_cmd()  { command -v "$1" &>/dev/null; }
is_installed_file() { [ -e "$1" ]; }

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

tool_status_badge() {
  local key="$1"
  if [ "$key" = "vm_guest_tools" ] && [ -z "$VIRT_TYPE" ]; then
    echo -e "${DIM}(n/a — bare metal)${NC}"
  elif [ -z "${TOOL_CHECK[$key]:-}" ]; then
    echo -e "${DIM}(action)${NC}"
  elif tool_is_installed "$key"; then
    echo -e "${GREEN}✓ installed${NC}"
  else
    echo -e "${DIM}○ not installed${NC}"
  fi
}

category_status_counts() {
  local cat="$1"
  local total=0 installed=0 key
  for key in ${CATEGORY_TOOLS[$cat]}; do
    total=$((total + 1))
    tool_is_installed "$key" && installed=$((installed + 1))
  done
  echo "$installed $total"
}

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
```

**What it does — this is what lets `list`/menus show ✓/○ without touching
the system:**

- Four `is_installed_*` primitives, one per install method a tool can use
  (apt package DB, pipx package list, a command on `$PATH`, or a specific
  file/dir existing).
- `TOOL_CHECK[key]` is a small DSL string like `"apt:spiderfoot"` or
  `"pipx:penelope cmd:penelope"` (space-separated, OR'd — first match
  wins). `tool_is_installed` parses `kind:value` pairs out of it and
  dispatches to the matching `is_installed_*` function. A `func:<name>`
  kind exists for tools whose "installed" state can't be expressed as one
  static check (e.g. BloodHound: apt package *or* the docker-compose
  quickstart already laid down — see `check_installed_bloodhound` in
  section 8).
- Important distinction: `TOOL_CHECK` is a **read-only mirror** used only
  for display (menus/`list`). Each `install_<key>` function still has its
  own guard-clause check at the top that's *actually* enforced before it
  runs anything — the two are meant to always agree, but if they ever
  drifted apart, the install function's own check is the one that matters.
- `category_status_counts`/`all_status_counts` just tally installed vs.
  total across a category or everything, for the `(N/M already installed)`
  text shown in menus and before an `install-all`/category-wide confirm
  prompt.

---

## 7. Tool definitions — the four install patterns

```bash
declare -A TOOL_NAME
declare -A TOOL_DESC

CATEGORY_KEYS=(osint webapp phishing ad privesc c2 pivot recon web winpostex cloud opsec system optimize)
declare -A CATEGORY_LABEL=(
  [osint]="OSINT"
  [webapp]="Web App Pentesting"
  [phishing]="Phishing"
  [ad]="Active Directory Tools"
  [privesc]="Privilege Escalation"
  [c2]="Command & Control / Shells"
  [pivot]="Pivoting & Tunneling"
  [recon]="Reconnaissance & Scanning"
  [web]="Web & File Transfer"
  [winpostex]="Windows Post-Exploitation Binaries"
  [cloud]="Cloud (AWS)"
  [opsec]="OPSEC"
  [system]="System & Quality of Life"
  [optimize]="System Optimization (VM/Bare-Metal)"
)
declare -A CATEGORY_TOOLS=(
  [osint]="theharvester spiderfoot amass sherlock maigret ghunt recon_ng dnsrecon sublist3r metagoofil exiftool holehe h8mail shodan_cli"
  [webapp]="burpsuite ffuf sqlmap nuclei feroxbuster wpscan nikto wfuzz whatweb testssl commix arjun jwt_tool xsstrike"
  [phishing]="gophish"
  [ad]="impacket bloodhound bloodhound_cli bloodhound_py bloodyad certipy_ad asrepcatcher ldapdomaindump netexec sccmsecrets pre2k bofhound pkinit_tools pywhisker targeted_kerberoast inveigh domain_password_spray adscan_pro responder coercer kerbrute enum4linux_ng sharphound rubeus"
  [privesc]="peass_ng pspy linux_exploit_suggester seatbelt privesccheck"
  [c2]="penelope sliver rlwrap php_reverse_shell netcat64 chisel donut evilginx"
  [pivot]="ligolo_ng"
  [recon]="naabu gobuster dirsearch smb_killer udpz"
  [web]="updog"
  [winpostex]="mimikatz lazagne juicypotatong sysinternals"
  [cloud]="aws_cli pacu"
  [opsec]="redwarden mangle proxychains_ng"
  [system]="sublime_text system_update"
  [optimize]="vm_guest_tools disable_power_mgmt silence_pcbeep"
)
```

**What it does:** every tool has a unique lowercase `key` (e.g. `naabu`,
`bloodhound_py`) that shows up in three parallel associative arrays
(`TOOL_NAME` = display name, `TOOL_DESC` = one-line description,
`TOOL_CHECK` = the install-state spec from section 6) plus one
`install_<key>` function that does the actual work. `CATEGORY_KEYS` is the
ordered list of category ids; `CATEGORY_TOOLS[cat]` is a space-separated
list of tool keys belonging to that category — this is the single list
that drives menus, `list`, and `install <category>`.

Every `install_<key>` function follows one of four shapes, matching
whichever `is_installed_*` check applies:

| Pattern | Guard clause | Install command | Example |
|---|---|---|---|
| apt | `is_installed_apt X && { skip ...; return 0; }` | `sudo apt-get install -y -qq X` | `install_gobuster` |
| pipx | `is_installed_pipx X && { skip ...; return 0; }` | `pipx install X` | `install_holehe` |
| command on PATH | `is_installed_cmd X && { skip ...; return 0; }` | varies (go install, curl\|bash, etc.) | `install_sliver` |
| downloaded file/clone | `is_installed_file "$TOOLS_DIR/..." && { skip ...; return 0; }` | `git clone` / `wget` into `$TOOLS_DIR` | `install_peass_ng` |

`naabu` (recon category) is the script's own worked "how to add a tool"
example — it combines two of these: an apt dependency (`libpcap-dev`,
handled by `check_tool`) plus a `go install` binary that lands outside
`$PATH` until `~/.zshrc` is re-sourced, so it checks the literal file at
`$HOME/go/bin/naabu` rather than `command -v naabu`.

---

## 8. Tool install functions, by category

The full `install_<key>` function for every tool follows below, grouped
exactly as they appear in the file (category comment headers included).
Rather than re-explain the same apt/pipx/git-clone boilerplate ~80 times,
each group gets one shared explanation of its pattern, and any function
that deviates from the standard shape gets its own callout underneath.

### Active Directory (`ad`)

```bash
TOOL_NAME[impacket]="Impacket"
TOOL_DESC[impacket]="Python classes for working with network protocols (SMB/Kerberos/etc.) — the backbone of most AD attack tooling."
TOOL_CHECK[impacket]="pipx:impacket"
install_impacket() {
  is_installed_pipx impacket && { skip "Impacket"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Impacket via pipx" python3 -m pipx install impacket
}

TOOL_NAME[bloodhound]="BloodHound (GUI/CE)"
TOOL_DESC[bloodhound]="Graph-based AD/Azure attack path analysis tool — self-hosted Community Edition web UI."
TOOL_CHECK[bloodhound]="func:check_installed_bloodhound"
_bh_engine=""
_bh_compose=""
choose_container_engine() {
  local have_docker=0 have_podman=0
  is_installed_cmd docker && have_docker=1
  is_installed_cmd podman && have_podman=1

  if [ "$have_docker" -eq 1 ] && [ "$have_podman" -eq 0 ]; then
    _bh_engine="docker"
  elif [ "$have_podman" -eq 1 ] && [ "$have_docker" -eq 0 ]; then
    _bh_engine="podman"
  elif [ "$have_docker" -eq 1 ] && [ "$have_podman" -eq 1 ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Both Docker and Podman found — which should run BloodHound CE? [docker/podman]: ")" choice
    [[ "$choice" =~ ^[Pp] ]] && _bh_engine="podman" || _bh_engine="docker"
  else
    read -rp "$(echo -e "${CYAN}?${NC} Neither Docker nor Podman found — which should be installed? [docker/podman]: ")" choice
    if [[ "$choice" =~ ^[Pp] ]]; then
      _bh_engine="podman"
      dry_or_run "Installing podman + podman-compose" sudo apt-get install -y -qq podman podman-compose
    else
      _bh_engine="docker"
      dry_or_run "Installing docker.io" sudo apt-get install -y -qq docker.io
      dry_or_run "Enabling Docker service" sudo systemctl enable --now docker
    fi
  fi

  if [ "$_bh_engine" = "docker" ]; then
    _bh_compose="sudo docker compose"
  elif is_installed_cmd podman-compose; then
    _bh_compose="podman-compose"
  else
    _bh_compose="podman compose"
  fi
  info "Using ${_bh_engine} (${_bh_compose}) for BloodHound CE"
}

check_installed_bloodhound() {
  is_installed_apt bloodhound && return 0
  is_installed_file "$TOOLS_DIR/bloodhound-ce/docker-compose.yml" && return 0
  return 1
}

install_bloodhound() {
  check_installed_bloodhound && { skip "BloodHound (GUI/CE)"; return 0; }

  if apt-cache show bloodhound &>/dev/null; then
    dry_or_run "Installing bloodhound" sudo apt-get install -y -qq bloodhound
    info "Run 'sudo bloodhound-cli install' to finish setup, then 'sudo bloodhound-cli start'."
    return 0
  fi

  warn "'bloodhound' isn't packaged for this distro (common on Parrot) — using the official docker-compose quickstart instead."
  choose_container_engine
  ensure_dir "$TOOLS_DIR/bloodhound-ce"
  dry_or_run "Downloading BloodHound CE docker-compose.yml" bash -c \
    "curl -fsSL https://ghst.ly/getbhce -o '$TOOLS_DIR/bloodhound-ce/docker-compose.yml'"
  dry_or_run "Pulling BloodHound CE images (${_bh_engine})" bash -c \
    "cd '$TOOLS_DIR/bloodhound-ce' && ${_bh_compose} pull"
  dry_or_run "Starting BloodHound CE (${_bh_engine})" bash -c \
    "cd '$TOOLS_DIR/bloodhound-ce' && ${_bh_compose} up -d"
  info "UI: http://localhost:8080/ui/login — initial admin password is in the logs:"
  echo "    cd '$TOOLS_DIR/bloodhound-ce' && ${_bh_compose} logs bloodhound | grep -i password"
}

TOOL_NAME[bloodhound_cli]="BloodHound CLI"
TOOL_DESC[bloodhound_cli]="Official CLI for managing a self-hosted BloodHound Community Edition deployment."
TOOL_CHECK[bloodhound_cli]="file:$TOOLS_DIR/bloodhound-cli/bloodhound-cli"
install_bloodhound_cli() {
  is_installed_file "$TOOLS_DIR/bloodhound-cli/bloodhound-cli" && { skip "BloodHound CLI"; return 0; }
  ensure_dir "$TOOLS_DIR/bloodhound-cli"
  dry_or_run "Downloading bloodhound-cli" bash -c \
    "wget -q -O '$TOOLS_DIR/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz' https://github.com/SpecterOps/bloodhound-cli/releases/latest/download/bloodhound-cli-linux-amd64.tar.gz"
  dry_or_run "Extracting bloodhound-cli" bash -c \
    "tar -xzf '$TOOLS_DIR/bloodhound-cli/bloodhound-cli-linux-amd64.tar.gz' -C '$TOOLS_DIR/bloodhound-cli' && chmod +x '$TOOLS_DIR/bloodhound-cli/bloodhound-cli'"
  info "Binary at: $TOOLS_DIR/bloodhound-cli/bloodhound-cli (symlink to /usr/local/bin if you want it on PATH)"
}

TOOL_NAME[bloodhound_py]="BloodHound.py (CE Ingestor)"
TOOL_DESC[bloodhound_py]="Python ingestor that collects AD data for BloodHound CE — adds 'bloodhound-ce-python' to PATH."
TOOL_CHECK[bloodhound_py]="pipx:bloodhound-ce"
install_bloodhound_py() {
  is_installed_pipx bloodhound-ce && { skip "BloodHound.py (CE Ingestor)"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing bloodhound-ce ingestor via pipx" pipx install bloodhound-ce
}

TOOL_NAME[bloodyad]="BloodyAD"
TOOL_DESC[bloodyad]="AD privilege escalation framework for DACL abuse (ACL-based attacks like write permissions on objects)."
TOOL_CHECK[bloodyad]="pipx:bloodyad"
install_bloodyad() {
  is_installed_pipx bloodyad && { skip "BloodyAD"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing bloodyAD via pipx" pipx install bloodyad
}

TOOL_NAME[certipy_ad]="Certipy"
TOOL_DESC[certipy_ad]="AD CS (Active Directory Certificate Services) enumeration and abuse tool — finds and exploits ESC1-style misconfigurations."
TOOL_CHECK[certipy_ad]="pipx:certipy-ad"
install_certipy_ad() {
  is_installed_pipx certipy-ad && { skip "Certipy"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Certipy via pipx" pipx install certipy-ad
}

TOOL_NAME[asrepcatcher]="ASRepCatcher"
TOOL_DESC[asrepcatcher]="Listens for and captures AS-REP hashes on the fly by manipulating DNS/timing during password-spray-style AS-REQs."
TOOL_CHECK[asrepcatcher]="pipx:ASRepCatcher cmd:asrepcatcher"
install_asrepcatcher() {
  is_installed_pipx ASRepCatcher && { skip "ASRepCatcher"; return 0; }
  is_installed_cmd asrepcatcher && { skip "ASRepCatcher"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing ASRepCatcher via pipx" pipx install git+https://github.com/Yaxxine7/ASRepCatcher
}

TOOL_NAME[ldapdomaindump]="ldapdomaindump"
TOOL_DESC[ldapdomaindump]="Dumps an AD domain via LDAP into human-readable HTML/JSON/greppable reports (users, groups, computers, policy)."
TOOL_CHECK[ldapdomaindump]="pipx:ldapdomaindump"
install_ldapdomaindump() {
  is_installed_pipx ldapdomaindump && { skip "ldapdomaindump"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing ldapdomaindump via pipx" pipx install ldapdomaindump
}

TOOL_NAME[netexec]="NetExec"
TOOL_DESC[netexec]="Swiss-army-knife network protocol pentesting tool (SMB/WinRM/LDAP/SSH/etc.) — spiritual successor to CrackMapExec."
TOOL_CHECK[netexec]="pipx:netexec"
install_netexec() {
  is_installed_pipx netexec && { skip "NetExec"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing NetExec via pipx" pipx install netexec
}

TOOL_NAME[sccmsecrets]="SCCMSecrets.py"
TOOL_DESC[sccmsecrets]="Exploits misconfigured SCCM (Configuration Manager) Policies/Network Access Accounts to extract credentials."
TOOL_CHECK[sccmsecrets]="file:$TOOLS_DIR/SCCMSecrets/.venv"
install_sccmsecrets() {
  is_installed_file "$TOOLS_DIR/SCCMSecrets/.venv" && { skip "SCCMSecrets.py"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning SCCMSecrets.py" git clone --quiet https://github.com/synacktiv/SCCMSecrets.git "$TOOLS_DIR/SCCMSecrets"
  dry_or_run "Creating venv for SCCMSecrets.py" python3 -m venv "$TOOLS_DIR/SCCMSecrets/.venv"
  dry_or_run "Installing SCCMSecrets.py requirements" bash -c \
    "'$TOOLS_DIR/SCCMSecrets/.venv/bin/pip' install -q -r '$TOOLS_DIR/SCCMSecrets/requirements.txt'"
  info "Run via: $TOOLS_DIR/SCCMSecrets/.venv/bin/python $TOOLS_DIR/SCCMSecrets/sccmsecrets.py"
}

TOOL_NAME[pre2k]="Pre2k"
TOOL_DESC[pre2k]="Finds and exploits pre-Windows 2000 compatible computer accounts with predictable default passwords."
TOOL_CHECK[pre2k]="pipx:pre2k"
install_pre2k() {
  is_installed_pipx pre2k && { skip "Pre2k"; return 0; }
  check_tool git git
  check_tool pipx pipx
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Pre2k" git clone --quiet https://github.com/garrettfoster13/pre2k.git "$TOOLS_DIR/pre2k"
  dry_or_run "Installing Pre2k via pipx" bash -c "cd '$TOOLS_DIR/pre2k' && pipx install ."
}

TOOL_NAME[bofhound]="bofhound"
TOOL_DESC[bofhound]="Parses Beacon Object File (BOF) output from Cobalt Strike/Sliver AD collection into BloodHound-importable JSON — OPSEC-friendly ingestion."
TOOL_CHECK[bofhound]="pipx:bofhound"
install_bofhound() {
  is_installed_pipx bofhound && { skip "bofhound"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing bofhound via pipx" pipx install bofhound
}

TOOL_NAME[pkinit_tools]="PKINITtools"
TOOL_DESC[pkinit_tools]="gettgtpkinit / getnthash / gets4uticket — Kerberos PKINIT abuse scripts (certificate-based auth attacks)."
TOOL_CHECK[pkinit_tools]="file:$HOME/.local/bin/gettgtpkinit.py"
install_pkinit_tools() {
  is_installed_file "$HOME/.local/bin/gettgtpkinit.py" && { skip "PKINITtools"; return 0; }
  ensure_dir "$HOME/.local/bin"
  for f in gettgtpkinit.py getnthash.py gets4uticket.py; do
    dry_or_run "Downloading ${f}" bash -c \
      "wget -q -O '$HOME/.local/bin/${f}' https://raw.githubusercontent.com/dirkjanm/PKINITtools/refs/heads/master/${f} && chmod +x '$HOME/.local/bin/${f}'"
  done
}

TOOL_NAME[pywhisker]="pywhisker"
TOOL_DESC[pywhisker]="Abuses msDS-KeyCredentialLink for Shadow Credentials attacks (adds attacker-controlled certs to an account)."
TOOL_CHECK[pywhisker]="file:$HOME/.local/bin/pywhisker.py"
install_pywhisker() {
  is_installed_file "$HOME/.local/bin/pywhisker.py" && { skip "pywhisker"; return 0; }
  ensure_dir "$HOME/.local/bin"
  dry_or_run "Downloading pywhisker.py" bash -c \
    "wget -q -O '$HOME/.local/bin/pywhisker.py' https://raw.githubusercontent.com/ShutdownRepo/pywhisker/refs/heads/main/pywhisker/pywhisker.py && chmod +x '$HOME/.local/bin/pywhisker.py'"
}

TOOL_NAME[targeted_kerberoast]="targetedKerberoast"
TOOL_DESC[targeted_kerberoast]="Kerberoasts accounts without needing an SPN-granting privilege — requests service tickets for accounts you specify."
TOOL_CHECK[targeted_kerberoast]="file:$HOME/.local/bin/targetedKerberoast.py"
install_targeted_kerberoast() {
  is_installed_file "$HOME/.local/bin/targetedKerberoast.py" && { skip "targetedKerberoast"; return 0; }
  ensure_dir "$HOME/.local/bin"
  dry_or_run "Downloading targetedKerberoast.py" bash -c \
    "wget -q -O '$HOME/.local/bin/targetedKerberoast.py' https://raw.githubusercontent.com/ShutdownRepo/targetedKerberoast/refs/heads/main/targetedKerberoast.py && chmod +x '$HOME/.local/bin/targetedKerberoast.py'"
}

TOOL_NAME[inveigh]="Inveigh"
TOOL_DESC[inveigh]="Windows-side LLMNR/NBNS/mDNS spoofer and man-in-the-middle tool (C#/PowerShell, run on a Windows host/relay point)."
TOOL_CHECK[inveigh]="file:$TOOLS_DIR/Inveigh"
install_inveigh() {
  is_installed_file "$TOOLS_DIR/Inveigh" && { skip "Inveigh"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Inveigh" git clone --quiet https://github.com/Kevin-Robertson/Inveigh "$TOOLS_DIR/Inveigh"
  info "Inveigh is a Windows tool — copy the repo's compiled binary or .ps1 to your target/relay Windows host."
}

TOOL_NAME[domain_password_spray]="DomainPasswordSpray"
TOOL_DESC[domain_password_spray]="PowerShell script for password-spraying an AD domain (respects lockout policy)."
TOOL_CHECK[domain_password_spray]="file:$TOOLS_DIR/windows-scripts/DomainPasswordSpray.ps1"
install_domain_password_spray() {
  is_installed_file "$TOOLS_DIR/windows-scripts/DomainPasswordSpray.ps1" && { skip "DomainPasswordSpray"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-scripts"
  dry_or_run "Downloading DomainPasswordSpray.ps1" bash -c \
    "wget -q -O '$TOOLS_DIR/windows-scripts/DomainPasswordSpray.ps1' https://raw.githubusercontent.com/dafthack/DomainPasswordSpray/master/DomainPasswordSpray.ps1"
}

TOOL_NAME[adscan_pro]="ADScan Pro"
TOOL_DESC[adscan_pro]="Automated AD scanning/enumeration tool with its own install+start lifecycle on top of the pipx package."
TOOL_CHECK[adscan_pro]="pipx:adscan"
install_adscan_pro() {
  is_installed_pipx adscan && { skip "ADScan Pro"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing ADScan Pro via pipx" pipx install adscan
  dry_or_run "Running 'adscan install' (initial setup)" adscan install
  info "Run 'adscan start' yourself when you're ready to launch it."
  info "Full guide: https://adscanpro.com/docs"
}

TOOL_NAME[responder]="Responder"
TOOL_DESC[responder]="LLMNR/NBT-NS/mDNS poisoner — captures NTLMv2 hashes from broadcast name-resolution traffic."
TOOL_CHECK[responder]="apt:responder"
install_responder() {
  is_installed_apt responder && { skip "Responder"; return 0; }
  dry_or_run "Installing responder" sudo apt-get install -y -qq responder
}

TOOL_NAME[coercer]="Coercer"
TOOL_DESC[coercer]="Automates authentication-coercion attacks (PetitPotam-style) against a list of targets to force them to auth to you."
TOOL_CHECK[coercer]="pipx:coercer"
install_coercer() {
  is_installed_pipx coercer && { skip "Coercer"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Coercer via pipx" pipx install coercer
}

TOOL_NAME[kerbrute]="Kerbrute"
TOOL_DESC[kerbrute]="Fast Kerberos pre-auth username enumeration and password spraying — no lockout-triggering LDAP/SMB binds."
TOOL_CHECK[kerbrute]="cmd:kerbrute file:$HOME/go/bin/kerbrute"
install_kerbrute() {
  if is_installed_cmd kerbrute || is_installed_file "$HOME/go/bin/kerbrute"; then
    skip "Kerbrute"
    return 0
  fi
  check_tool go golang-go
  dry_or_run "Installing kerbrute via go install" go install github.com/ropnop/kerbrute@latest
  if ! grep -q 'HOME/go/bin' "$HOME/.zshrc" 2>/dev/null; then
    echo 'export PATH=$PATH:$HOME/go/bin' >> "$HOME/.zshrc"
    info "Added \$HOME/go/bin to PATH in ~/.zshrc — restart your shell or 'source ~/.zshrc'"
  fi
}

TOOL_NAME[enum4linux_ng]="enum4linux-ng"
TOOL_DESC[enum4linux_ng]="Modernized SMB/AD enumeration (users, groups, shares, policy) — actively maintained successor to enum4linux."
TOOL_CHECK[enum4linux_ng]="apt:enum4linux-ng"
install_enum4linux_ng() {
  is_installed_apt enum4linux-ng && { skip "enum4linux-ng"; return 0; }
  dry_or_run "Installing enum4linux-ng" sudo apt-get install -y -qq enum4linux-ng
}

TOOL_NAME[sharphound]="SharpHound"
TOOL_DESC[sharphound]="Official native Windows BloodHound collector — an OPSEC-tunable alternative to the Python ingestor for on-host collection."
TOOL_CHECK[sharphound]="file:$TOOLS_DIR/windows-bins/SharpHound.zip"
install_sharphound() {
  is_installed_file "$TOOLS_DIR/windows-bins/SharpHound.zip" && { skip "SharpHound"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading SharpHound" bash -c \
    "wget -q -O '$TOOLS_DIR/windows-bins/SharpHound.zip' https://github.com/SpecterOps/SharpHound/releases/latest/download/SharpHound.zip"
  info "Windows tool — copy SharpHound.exe/.ps1 from the zip to your target/relay Windows host."
}

TOOL_NAME[rubeus]="Rubeus"
TOOL_DESC[rubeus]="Kerberos ticket abuse toolkit (ticket requests/renewal, kerberoasting, ASREPRoasting, ticket harvesting) — .NET, standard Impacket companion."
TOOL_CHECK[rubeus]="file:$TOOLS_DIR/Rubeus"
install_rubeus() {
  is_installed_file "$TOOLS_DIR/Rubeus" && { skip "Rubeus"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Rubeus" git clone --quiet https://github.com/GhostPack/Rubeus "$TOOLS_DIR/Rubeus"
  info "GhostPack ships source only (by design, to avoid stale AV signatures on prebuilt binaries)."
  info "Build with Visual Studio or 'msbuild Rubeus.sln' on a Windows dev box, then transfer the compiled .exe."
}
```

**Shared explanation:** most of these are one of the four standard
patterns from section 7 (pipx install, apt install, or a git-clone). The
notable exceptions:

- **`install_bloodhound`** is the most complex function in the whole
  script. It first tries the apt package (works on Kali); if that package
  doesn't exist on the current distro's repos (`apt-cache show` returns
  nothing — the common case on Parrot), it falls back to BloodHound CE's
  official docker-compose quickstart. `choose_container_engine` picks
  Docker or Podman (auto-picking if only one is present, asking if both or
  neither are), and sets two globals (`_bh_engine`, `_bh_compose`) that the
  rest of the function and its log-viewing hint reuse.
- **AD `.py` scripts downloaded straight to `~/.local/bin`**
  (`pkinit_tools`, `pywhisker`, `targeted_kerberoast`) are single-file
  upstream scripts with no packaging at all — `wget` + `chmod +x` directly
  into a directory that's already on `$PATH` by pipx's own convention.
- **`install_kerbrute`** uses `go install` (not apt/pipx) because it's a Go
  tool with no Debian package; the binary lands in `~/go/bin`, which isn't
  on `$PATH` by default, so the function appends an `export PATH=...` line
  to `~/.zshrc` the first time (idempotently — it checks `grep -q` first).
- **`install_sccmsecrets`/others ending in a git-clone + venv** — clone,
  `python3 -m venv`, then `pip install -r requirements.txt` *inside that
  venv specifically* (never the system Python) so nothing pollutes global
  `pip`.

### Command & Control / Shells (`c2`)

```bash
TOOL_NAME[penelope]="Penelope"
TOOL_DESC[penelope]="Modern netcat replacement / shell handler for RCE post-exploitation — auto-upgrades shells, logging, more."
TOOL_CHECK[penelope]="pipx:penelope cmd:penelope"
install_penelope() {
  is_installed_pipx penelope && { skip "Penelope"; return 0; }
  is_installed_cmd penelope && { skip "Penelope"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Penelope via pipx" pipx install git+https://github.com/brightio/penelope
}

TOOL_NAME[sliver]="Sliver C2"
TOOL_DESC[sliver]="Full-featured, open-source C2 framework (Cobalt Strike-style implants, cross-platform)."
TOOL_CHECK[sliver]="cmd:sliver-server"
install_sliver() {
  is_installed_cmd sliver-server && { skip "Sliver C2"; return 0; }
  dry_or_run "Installing Sliver C2" bash -c "curl -fsSL https://sliver.sh/install | sudo bash"
  dry_or_run "Enabling Sliver service" sudo systemctl enable sliver
  dry_or_run "Installing mingw-w64 (for Windows payload builds)" sudo apt-get install -y -qq mingw-w64
}

TOOL_NAME[rlwrap]="rlwrap"
TOOL_DESC[rlwrap]="Readline wrapper — gives raw netcat shells command history and arrow-key line editing before you upgrade them."
TOOL_CHECK[rlwrap]="apt:rlwrap"
install_rlwrap() {
  is_installed_apt rlwrap && { skip "rlwrap"; return 0; }
  dry_or_run "Installing rlwrap" sudo apt-get install -y -qq rlwrap
}

TOOL_NAME[php_reverse_shell]="PHP Reverse Shell"
TOOL_DESC[php_reverse_shell]="Single-file PHP reverse shell script for web app RCE / file upload exploitation."
TOOL_CHECK[php_reverse_shell]="file:$TOOLS_DIR/shells/php_reverse_shell.php"
install_php_reverse_shell() {
  is_installed_file "$TOOLS_DIR/shells/php_reverse_shell.php" && { skip "PHP Reverse Shell"; return 0; }
  ensure_dir "$TOOLS_DIR/shells"
  dry_or_run "Downloading php_reverse_shell.php" bash -c \
    "wget -q -O '$TOOLS_DIR/shells/php_reverse_shell.php' https://raw.githubusercontent.com/ivan-sincek/php-reverse-shell/refs/heads/master/src/reverse/php_reverse_shell.php"
}

TOOL_NAME[netcat64]="Netcat64 (Windows)"
TOOL_DESC[netcat64]="Static nc64.exe binary for Windows targets — reverse/bind shells on hosts with no netcat installed."
TOOL_CHECK[netcat64]="file:$TOOLS_DIR/windows-bins/nc64.exe"
install_netcat64() {
  is_installed_file "$TOOLS_DIR/windows-bins/nc64.exe" && { skip "Netcat64"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading nc64.exe" bash -c \
    "wget -q -O '$TOOLS_DIR/windows-bins/nc64.exe' https://github.com/int0x33/nc.exe/raw/refs/heads/master/nc64.exe"
}

TOOL_NAME[chisel]="Chisel"
TOOL_DESC[chisel]="Single-binary fast TCP/UDP tunneling over HTTP — pairs with Ligolo-ng for pivoting into hosts already reached via C2."
TOOL_CHECK[chisel]="file:$TOOLS_DIR/chisel"
install_chisel() {
  is_installed_file "$TOOLS_DIR/chisel" && { skip "Chisel"; return 0; }
  ensure_dir "$TOOLS_DIR"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest Chisel release from the GitHub API and download+extract its linux_amd64 binary"
  else
    local url
    url="$(curl -fsSL https://api.github.com/repos/jpillora/chisel/releases/latest | grep -Po '"browser_download_url":\s*"\K[^"]*linux_amd64\.gz' | head -1)"
    if [ -z "$url" ]; then
      error "Couldn't resolve the latest Chisel linux_amd64 release asset from the GitHub API — check network/rate limits and try again."
      return 1
    fi
    run_step "Downloading Chisel" wget -q -O "$TOOLS_DIR/chisel.gz" "$url"
    run_step "Extracting Chisel" gunzip -f "$TOOLS_DIR/chisel.gz"
    run_step "Making chisel executable" chmod +x "$TOOLS_DIR/chisel"
  fi
  info "Binary at $TOOLS_DIR/chisel — symlink to /usr/local/bin if you want it on PATH."
}

TOOL_NAME[donut]="Donut"
TOOL_DESC[donut]="Converts PE/.NET assemblies into position-independent shellcode — used to build custom Sliver stagers/loaders."
TOOL_CHECK[donut]="file:$TOOLS_DIR/donut/donut"
install_donut() {
  is_installed_file "$TOOLS_DIR/donut/donut" && { skip "Donut"; return 0; }
  check_tool git git
  check_tool make make
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Donut" git clone --quiet https://github.com/TheWover/donut.git "$TOOLS_DIR/donut"
  dry_or_run "Building Donut" bash -c "cd '$TOOLS_DIR/donut' && make"
  info "Binary at $TOOLS_DIR/donut/donut"
}

TOOL_NAME[evilginx]="Evilginx"
TOOL_DESC[evilginx]="Reverse-proxy phishing framework for session/token capture (bypasses simple MFA) — often the initial-access step feeding a C2 op."
TOOL_CHECK[evilginx]="file:$TOOLS_DIR/evilginx2/build/evilginx"
install_evilginx() {
  is_installed_file "$TOOLS_DIR/evilginx2/build/evilginx" && { skip "Evilginx"; return 0; }
  check_tool git git
  check_tool go golang-go
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Evilginx" git clone --quiet https://github.com/kgretzky/evilginx2.git "$TOOLS_DIR/evilginx2"
  dry_or_run "Building Evilginx" bash -c "cd '$TOOLS_DIR/evilginx2' && make"
  info "Binary + phishlets/redirectors at $TOOLS_DIR/evilginx2/build — run 'sudo ./evilginx' from that directory."
}
```

**Callouts:**

- **`install_sliver`** is the one tool installed via a `curl | sudo bash`
  upstream installer script (Sliver's own official install method), plus
  enabling it as a systemd service and installing `mingw-w64` (needed to
  cross-compile Windows implants).
- **`install_chisel`** (and `install_gophish` later) don't have a fixed
  download URL — GitHub's "latest release" doesn't have a stable link, so
  the function calls the GitHub REST API (`api.github.com/repos/.../releases/latest`)
  and greps the JSON for the `linux_amd64` asset's `browser_download_url`
  with `grep -Po`. This only runs for real (non-dry-run) installs, since
  there's nothing meaningful to "preview" from a network call.
- **`install_donut`/`install_evilginx`** are the two tools built from
  source locally (`make`) rather than downloaded pre-built.

### Pivoting & Tunneling (`pivot`)

```bash
TOOL_NAME[ligolo_ng]="Ligolo-ng"
TOOL_DESC[ligolo_ng]="Tunneling/pivoting tool using TUN interfaces — reach internal networks through a compromised host."
TOOL_CHECK[ligolo_ng]="file:$TOOLS_DIR/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz"
install_ligolo_ng() {
  is_installed_file "$TOOLS_DIR/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz" && { skip "Ligolo-ng"; return 0; }
  ensure_dir "$TOOLS_DIR/ligolo-ng"
  dry_or_run "Downloading ligolo-ng proxy (Linux)" bash -c \
    "wget -q -O '$TOOLS_DIR/ligolo-ng/ligolo-ng_proxy_linux_amd64.tar.gz' https://github.com/nicocha30/ligolo-ng/releases/download/v0.8.2/ligolo-ng_proxy_0.8.2_linux_amd64.tar.gz"
  dry_or_run "Downloading ligolo-ng agent (Windows)" bash -c \
    "wget -q -O '$TOOLS_DIR/ligolo-ng/ligolo-ng_agent_windows_amd64.zip' https://github.com/nicocha30/ligolo-ng/releases/download/v0.8.2/ligolo-ng_agent_0.8.2_windows_amd64.zip"
  info "Extract the proxy tarball locally; drop the agent zip's .exe on the target."
}
```

**Callout:** unlike Chisel/GoPhish, this pins an exact version
(`v0.8.2`) in the URL rather than resolving "latest" dynamically — worth
bumping by hand occasionally.

### Reconnaissance & Scanning (`recon`)

```bash
TOOL_NAME[naabu]="Naabu"
TOOL_DESC[naabu]="Fast Go-based port scanner from ProjectDiscovery — built for chaining into other recon tools."
TOOL_CHECK[naabu]="cmd:naabu file:$HOME/go/bin/naabu"
install_naabu() {
  if is_installed_cmd naabu || is_installed_file "$HOME/go/bin/naabu"; then
    skip "Naabu"
    return 0
  fi
  check_tool go golang-go
  dry_or_run "Installing libpcap-dev" sudo apt-get install -y -qq libpcap-dev
  dry_or_run "Installing naabu via go install" go install -v github.com/projectdiscovery/naabu/v2/cmd/naabu@latest
  if ! grep -q 'HOME/go/bin' "$HOME/.zshrc" 2>/dev/null; then
    echo 'export PATH=$PATH:$HOME/go/bin' >> "$HOME/.zshrc"
    info "Added \$HOME/go/bin to PATH in ~/.zshrc — restart your shell or 'source ~/.zshrc'"
  fi
}

TOOL_NAME[gobuster]="Gobuster"
TOOL_DESC[gobuster]="Fast Go-based directory/DNS/vhost brute-forcer."
TOOL_CHECK[gobuster]="apt:gobuster"
install_gobuster() {
  is_installed_apt gobuster && { skip "Gobuster"; return 0; }
  dry_or_run "Installing gobuster" sudo apt-get install -y -qq gobuster
}

TOOL_NAME[dirsearch]="Dirsearch"
TOOL_DESC[dirsearch]="Directory/file brute-forcer for web content discovery."
TOOL_CHECK[dirsearch]="apt:dirsearch"
install_dirsearch() {
  is_installed_apt dirsearch && { skip "Dirsearch"; return 0; }
  dry_or_run "Installing dirsearch" sudo apt-get install -y -qq dirsearch
}

TOOL_NAME[smb_killer]="SMB_Killer.py"
TOOL_DESC[smb_killer]="Forces SMB signing-off targets to respond, useful for relay-attack setup validation."
TOOL_CHECK[smb_killer]="file:$TOOLS_DIR/SMB_Killer.py"
install_smb_killer() {
  is_installed_file "$TOOLS_DIR/SMB_Killer.py" && { skip "SMB_Killer.py"; return 0; }
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Downloading SMB_Killer.py" bash -c \
    "wget -q -O '$TOOLS_DIR/SMB_Killer.py' https://raw.githubusercontent.com/overgrowncarrot1/SMB_Killer/refs/heads/main/SMB_Killer.py"
}

TOOL_NAME[udpz]="UDPz"
TOOL_DESC[udpz]="Docker-based UDP service scanner/prober — installs a native-feeling 'udpz' wrapper command backed by a container."
TOOL_CHECK[udpz]="file:/usr/local/bin/udpz"
install_udpz() {
  is_installed_file "/usr/local/bin/udpz" && { skip "UDPz"; return 0; }
  check_tool docker docker.io
  dry_or_run "Starting Docker service" sudo systemctl enable --now docker
  ensure_dir "$TOOLS_DIR/udpz"
  dry_or_run "Cloning UDPz" git clone --quiet https://github.com/FalconOpsLLC/udpz.git "$TOOLS_DIR/udpz"
  dry_or_run "Building UDPz Docker image" bash -c "cd '$TOOLS_DIR/udpz' && sudo docker build --tag=udpz --network=host ."
  dry_or_run "Adding user to docker group" sudo usermod -aG docker "$(whoami)"

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would write wrapper script to /usr/local/bin/udpz"
  else
    sudo tee /usr/local/bin/udpz > /dev/null << 'WRAPPER_EOF'
#!/bin/bash
set -e
UDPZ_IMAGE="udpz"
if ! docker info >/dev/null 2>&1; then
  echo "Error: Cannot access Docker. Try: sudo systemctl start docker" >&2
  exit 1
fi
if [[ "$(docker images -q $UDPZ_IMAGE 2> /dev/null)" == "" ]]; then
  echo "Error: UDPz image not found. Rebuild via redforge." >&2
  exit 1
fi
docker run --rm --network="host" --name="udpz" --volume="$(pwd):/output" -it "$UDPZ_IMAGE" "$@"
WRAPPER_EOF
    sudo chmod +x /usr/local/bin/udpz
  fi
  info "udpz command installed to /usr/local/bin — log out/in for docker group to apply."
}
```

**Callout:** `install_udpz` is the most involved "download → build → wire
up" function in the script — it builds a local Docker image, then
`sudo tee`s a small bash wrapper script (using a *second*, unquoted-marker
heredoc, `<< 'WRAPPER_EOF'`, so none of `$UDPZ_IMAGE`/`$(pwd)` inside it get
expanded by RedForge itself — they're meant to be evaluated later, when
`udpz` actually runs) into `/usr/local/bin/udpz`, so the container is
invoked with a plain `udpz <args>` instead of a long `docker run ...` line.

### Web & File Transfer (`web`)

```bash
TOOL_NAME[updog]="Updog"
TOOL_DESC[updog]="SimpleHTTPServer replacement with upload support, ad hoc SSL, and basic auth — quick file transfer during engagements."
TOOL_CHECK[updog]="pipx:updog"
install_updog() {
  is_installed_pipx updog && { skip "Updog"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Updog via pipx" pipx install updog
}
```

Standard pipx pattern — no deviation.

### Windows Post-Exploitation Binaries (`winpostex`)

```bash
TOOL_NAME[mimikatz]="Mimikatz"
TOOL_DESC[mimikatz]="Credential extraction tool for Windows (LSASS dumping, Kerberos ticket abuse, etc.)."
TOOL_CHECK[mimikatz]="file:$TOOLS_DIR/windows-bins/mimikatz_trunk.zip"
install_mimikatz() {
  is_installed_file "$TOOLS_DIR/windows-bins/mimikatz_trunk.zip" && { skip "Mimikatz"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading mimikatz" bash -c \
    "wget -q -O '$TOOLS_DIR/windows-bins/mimikatz_trunk.zip' https://github.com/gentilkiwi/mimikatz/releases/download/2.2.0-20220919/mimikatz_trunk.zip"
}

TOOL_NAME[lazagne]="LaZagne"
TOOL_DESC[lazagne]="Retrieves passwords stored locally on a Windows host (browsers, WiFi, mail clients, etc.)."
TOOL_CHECK[lazagne]="file:$TOOLS_DIR/windows-bins/LaZagne.exe"
install_lazagne() {
  is_installed_file "$TOOLS_DIR/windows-bins/LaZagne.exe" && { skip "LaZagne"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading LaZagne.exe" bash -c \
    "wget -q -O '$TOOLS_DIR/windows-bins/LaZagne.exe' https://github.com/AlessandroZ/LaZagne/releases/download/v2.4.7/LaZagne.exe"
}

TOOL_NAME[juicypotatong]="JuicyPotatoNG"
TOOL_DESC[juicypotatong]="Windows privilege escalation via token impersonation (successor to JuicyPotato/RoguePotato)."
TOOL_CHECK[juicypotatong]="file:$TOOLS_DIR/windows-bins/JuicyPotatoNG.zip"
install_juicypotatong() {
  is_installed_file "$TOOLS_DIR/windows-bins/JuicyPotatoNG.zip" && { skip "JuicyPotatoNG"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading JuicyPotatoNG" bash -c \
    "wget -q -O '$TOOLS_DIR/windows-bins/JuicyPotatoNG.zip' https://github.com/antonioCoco/JuicyPotatoNG/releases/download/v1.1/JuicyPotatoNG.zip"
}

TOOL_NAME[sysinternals]="Sysinternals Suite"
TOOL_DESC[sysinternals]="Microsoft's official Windows admin/troubleshooting toolset — useful for living-off-the-land style operations."
TOOL_CHECK[sysinternals]="file:$TOOLS_DIR/windows-bins/SysinternalsSuite"
install_sysinternals() {
  is_installed_file "$TOOLS_DIR/windows-bins/SysinternalsSuite" && { skip "Sysinternals Suite"; return 0; }
  ensure_dir "$TOOLS_DIR/windows-bins"
  dry_or_run "Downloading Sysinternals Suite" bash -c \
    "wget -q -O '$TOOLS_DIR/windows-bins/SysinternalsSuite.zip' https://download.sysinternals.com/files/SysinternalsSuite.zip"
  dry_or_run "Extracting Sysinternals Suite" bash -c \
    "unzip -q -o '$TOOLS_DIR/windows-bins/SysinternalsSuite.zip' -d '$TOOLS_DIR/windows-bins/SysinternalsSuite/'"
}
```

All four are plain "download a Windows binary/zip into `$TOOLS_DIR/windows-bins`
for later transfer to a target" — nothing runs on the Kali/Parrot box
itself.

### Privilege Escalation (`privesc`)

```bash
TOOL_NAME[peass_ng]="PEASS-ng (linPEAS/winPEAS)"
TOOL_DESC[peass_ng]="The canonical automated priv-esc enumeration pair — linPEAS.sh runs as-is, winPEAS ships prebuilt .exe binaries in the same repo."
TOOL_CHECK[peass_ng]="file:$TOOLS_DIR/PEASS-ng"
install_peass_ng() {
  is_installed_file "$TOOLS_DIR/PEASS-ng" && { skip "PEASS-ng (linPEAS/winPEAS)"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning PEASS-ng" git clone --quiet https://github.com/peass-ng/PEASS-ng.git "$TOOLS_DIR/PEASS-ng"
  info "linPEAS: $TOOLS_DIR/PEASS-ng/linPEAS/linpeas.sh (run directly on a Linux target)"
  info "winPEAS: prebuilt exes under $TOOLS_DIR/PEASS-ng/winPEAS/winPEASexe/binaries/"
}

TOOL_NAME[pspy]="pspy"
TOOL_DESC[pspy]="Root-less Linux process/cron monitoring — catches scheduled-task and cron-based privesc paths without needing privileges to view them."
TOOL_CHECK[pspy]="file:$TOOLS_DIR/pspy64"
install_pspy() {
  is_installed_file "$TOOLS_DIR/pspy64" && { skip "pspy"; return 0; }
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Downloading pspy64" bash -c \
    "wget -q -O '$TOOLS_DIR/pspy64' https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64 && chmod +x '$TOOLS_DIR/pspy64'"
  info "Static binary, no deps — copy $TOOLS_DIR/pspy64 to a Linux target and run it directly."
}

TOOL_NAME[linux_exploit_suggester]="linux-exploit-suggester"
TOOL_DESC[linux_exploit_suggester]="Suggests known local-privesc kernel/CVE exploits based on the target's kernel version and installed packages."
TOOL_CHECK[linux_exploit_suggester]="file:$TOOLS_DIR/linux-exploit-suggester"
install_linux_exploit_suggester() {
  is_installed_file "$TOOLS_DIR/linux-exploit-suggester" && { skip "linux-exploit-suggester"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning linux-exploit-suggester" git clone --quiet https://github.com/mzet-/linux-exploit-suggester.git "$TOOLS_DIR/linux-exploit-suggester"
  dry_or_run "Making les.sh executable" chmod +x "$TOOLS_DIR/linux-exploit-suggester/les.sh"
  info "Run directly on a Linux target: $TOOLS_DIR/linux-exploit-suggester/les.sh"
}

TOOL_NAME[seatbelt]="Seatbelt"
TOOL_DESC[seatbelt]=".NET Windows situational-awareness/privesc-check tool (GhostPack) — patch level, AV, autologon creds, tokens, etc."
TOOL_CHECK[seatbelt]="file:$TOOLS_DIR/Seatbelt"
install_seatbelt() {
  is_installed_file "$TOOLS_DIR/Seatbelt" && { skip "Seatbelt"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Seatbelt" git clone --quiet https://github.com/GhostPack/Seatbelt "$TOOLS_DIR/Seatbelt"
  info "GhostPack ships source only — build with Visual Studio or 'msbuild Seatbelt.sln' on Windows, then transfer the .exe."
}

TOOL_NAME[privesccheck]="PrivescCheck"
TOOL_DESC[privesccheck]="PowerShell equivalent of winPEAS/PowerUp — useful on hosts where dropping a .NET binary is too loud."
TOOL_CHECK[privesccheck]="file:$TOOLS_DIR/PrivescCheck"
install_privesccheck() {
  is_installed_file "$TOOLS_DIR/PrivescCheck" && { skip "PrivescCheck"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning PrivescCheck" git clone --quiet https://github.com/itm4n/PrivescCheck.git "$TOOLS_DIR/PrivescCheck"
  info "Windows tool — copy $TOOLS_DIR/PrivescCheck/PrivescCheck.ps1 to your target/relay Windows host."
}
```

All straightforward `git clone` into `$TOOLS_DIR`; the `info` line after
each tells you exactly what to run and where, since none of these get
executed on the attack box itself (they're meant to run *on* a target).

### System & Quality of Life (`system`)

```bash
TOOL_NAME[sublime_text]="Sublime Text"
TOOL_DESC[sublime_text]="Text editor, useful for quick script edits/report writing outside a full IDE."
TOOL_CHECK[sublime_text]="apt:sublime-text"
install_sublime_text() {
  is_installed_apt sublime-text && { skip "Sublime Text"; return 0; }
  ensure_dir "/etc/apt/keyrings"
  dry_or_run "Adding Sublime Text GPG key" bash -c \
    "wget -qO - https://download.sublimetext.com/sublimehq-pub.gpg | sudo tee /etc/apt/keyrings/sublimehq-pub.asc > /dev/null"
  dry_or_run "Adding Sublime Text apt source" bash -c \
    "echo -e 'Types: deb\nURIs: https://download.sublimetext.com/\nSuites: apt/stable/\nSigned-By: /etc/apt/keyrings/sublimehq-pub.asc' | sudo tee /etc/apt/sources.list.d/sublime-text.sources > /dev/null"
  dry_or_run "Updating apt (to recognize the new Sublime Text repo)" sudo apt-get update -qq
  dry_or_run "Installing sublime-text" sudo apt-get install -y -qq sublime-text
}

TOOL_NAME[system_update]="System Update (reminder)"
TOOL_DESC[system_update]="Not automated on purpose — prints the commands to run yourself: apt update/upgrade + updatedb."
install_system_update() {
  info "Run these yourself when you're ready:"
  echo "    sudo apt update && sudo apt upgrade -y"
  echo "    sudo updatedb"
}
```

**Callout:** `install_sublime_text` is the **only** tool that adds a
third-party apt repository (GPG key + `.sources` file, the modern
`deb822`-style format) rather than relying on the distro's own repos —
because Sublime Text isn't in Kali's or Parrot's repos at all. Since apt
has no way to know a package exists until it re-indexes, this is also the
only function in the script that calls `apt-get update` itself — everyone
else relies on you having done that already (per the banner's reminder).
`install_system_update` isn't an install at all — it has no `TOOL_CHECK`
entry (so it always shows `(action)` in listings, not ✓/○) and just prints
the two commands you'd run yourself.

### OPSEC (`opsec`)

```bash
TOOL_NAME[redwarden]="RedWarden"
TOOL_DESC[redwarden]="Malleable C2 redirector — filters/cloaks traffic in front of a listener (Sliver, etc.) based on request fingerprinting."
TOOL_CHECK[redwarden]="file:$TOOLS_DIR/RedWarden/venv"
install_redwarden() {
  is_installed_file "$TOOLS_DIR/RedWarden/venv" && { skip "RedWarden"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning RedWarden" git clone --quiet https://github.com/mgeeky/RedWarden.git "$TOOLS_DIR/RedWarden"
  dry_or_run "Creating venv for RedWarden" python3 -m venv "$TOOLS_DIR/RedWarden/venv"
  dry_or_run "Installing RedWarden requirements" bash -c \
    "'$TOOLS_DIR/RedWarden/venv/bin/pip' install -q -r '$TOOLS_DIR/RedWarden/requirements.txt'"
  info "Run via: $TOOLS_DIR/RedWarden/venv/bin/python $TOOLS_DIR/RedWarden/redwarden.py -c <config.yaml>"
}

TOOL_NAME[mangle]="Mangle"
TOOL_DESC[mangle]="Randomizes PE metadata/signatures on generated payloads (Sliver implants, etc.) to dodge static AV/EDR signatures."
TOOL_CHECK[mangle]="cmd:Mangle file:$HOME/go/bin/Mangle"
install_mangle() {
  if is_installed_cmd Mangle || is_installed_file "$HOME/go/bin/Mangle"; then
    skip "Mangle"
    return 0
  fi
  check_tool go golang-go
  dry_or_run "Installing Mangle via go install" go install github.com/optiv/Mangle@latest
  if ! grep -q 'HOME/go/bin' "$HOME/.zshrc" 2>/dev/null; then
    echo 'export PATH=$PATH:$HOME/go/bin' >> "$HOME/.zshrc"
    info "Added \$HOME/go/bin to PATH in ~/.zshrc — restart your shell or 'source ~/.zshrc'"
  fi
}

TOOL_NAME[proxychains_ng]="proxychains-ng"
TOOL_DESC[proxychains_ng]="Force any TCP client through a SOCKS/HTTP proxy chain — routes tools through your pivots/C2 egress."
TOOL_CHECK[proxychains_ng]="apt:proxychains4"
install_proxychains_ng() {
  is_installed_apt proxychains4 && { skip "proxychains-ng"; return 0; }
  dry_or_run "Installing proxychains4" sudo apt-get install -y -qq proxychains4
}
```

Same patterns as before (git-clone+venv, go-install+PATH, apt).

### Cloud — AWS (`cloud`)

```bash
TOOL_NAME[aws_cli]="AWS CLI"
TOOL_DESC[aws_cli]="Official AWS command-line tool — credentials/session setup that Pacu and most AWS attack tooling build on top of."
TOOL_CHECK[aws_cli]="cmd:aws"
install_aws_cli() {
  is_installed_cmd aws && { skip "AWS CLI"; return 0; }
  ensure_dir "$TOOLS_DIR/aws-cli"
  dry_or_run "Downloading AWS CLI v2 installer" bash -c \
    "curl -fsSL 'https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip' -o '$TOOLS_DIR/aws-cli/awscliv2.zip'"
  dry_or_run "Extracting AWS CLI v2 installer" bash -c \
    "unzip -q -o '$TOOLS_DIR/aws-cli/awscliv2.zip' -d '$TOOLS_DIR/aws-cli'"
  dry_or_run "Running AWS CLI v2 installer" sudo "$TOOLS_DIR/aws-cli/aws/install"
  info "Run 'aws configure' to set your access key/secret before using Pacu or any AWS tooling."
}

TOOL_NAME[pacu]="Pacu"
TOOL_DESC[pacu]="AWS exploitation framework (Rhino Security Labs) — enumeration, privesc, persistence, and exfil modules against an AWS account."
TOOL_CHECK[pacu]="file:$TOOLS_DIR/pacu"
install_pacu() {
  is_installed_file "$TOOLS_DIR/pacu" && { skip "Pacu"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning Pacu" git clone --quiet https://github.com/RhinoSecurityLabs/pacu.git "$TOOLS_DIR/pacu"
  dry_or_run "Running Pacu's install.sh (sets up its own venv)" bash -c "cd '$TOOLS_DIR/pacu' && sh install.sh"
  info "Requires the AWS CLI tool's credentials (or its own 'set_keys') — launch with: cd $TOOLS_DIR/pacu && sh pacu.sh"
}
```

**Callout:** `install_aws_cli` runs AWS's own official installer binary
(`aws/install`) after extracting it — the only tool installed via a
vendor-shipped installer script rather than apt/pipx/git.

### Phishing (`phishing`)

```bash
TOOL_NAME[gophish]="GoPhish"
TOOL_DESC[gophish]="Open-source phishing campaign framework — templates, landing pages, tracking, and result dashboards."
TOOL_CHECK[gophish]="file:$TOOLS_DIR/gophish"
install_gophish() {
  is_installed_file "$TOOLS_DIR/gophish" && { skip "GoPhish"; return 0; }
  ensure_dir "$TOOLS_DIR/gophish"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would resolve the latest GoPhish release from the GitHub API and download+extract its linux-64bit zip"
  else
    local url
    url="$(curl -fsSL https://api.github.com/repos/gophish/gophish/releases/latest | grep -Po '"browser_download_url":\s*"\K[^"]*linux-64bit\.zip' | head -1)"
    if [ -z "$url" ]; then
      error "Couldn't resolve the latest GoPhish linux-64bit release asset from the GitHub API — check network/rate limits and try again."
      return 1
    fi
    run_step "Downloading GoPhish" wget -q -O "$TOOLS_DIR/gophish/gophish.zip" "$url"
    run_step "Extracting GoPhish" unzip -q -o "$TOOLS_DIR/gophish/gophish.zip" -d "$TOOLS_DIR/gophish"
    run_step "Making gophish binary executable" chmod +x "$TOOLS_DIR/gophish/gophish"
  fi
  info "Launch with: cd $TOOLS_DIR/gophish && sudo ./gophish — admin UI defaults to https://127.0.0.1:3333"
  info "First-run admin password is printed to the console/log on initial launch."
}
```

Same GitHub-API "resolve latest release" pattern as Chisel (section
above).

### System Optimization — VM/Bare-Metal (`optimize`)

```bash
TOOL_NAME[vm_guest_tools]="VM Guest Tools"
TOOL_DESC[vm_guest_tools]="Installs the guest-additions package matching the detected hypervisor (VMware/VirtualBox/QEMU-KVM). No-op on bare metal."
TOOL_CHECK[vm_guest_tools]="func:check_installed_vm_guest_tools"
check_installed_vm_guest_tools() {
  case "$VIRT_TYPE" in
    vmware)             is_installed_apt open-vm-tools-desktop ;;
    oracle|virtualbox)  is_installed_apt virtualbox-guest-x11 ;;
    kvm|qemu)            is_installed_apt spice-vdagent ;;
    *)                   return 1 ;;
  esac
}
install_vm_guest_tools() {
  if [ -z "$VIRT_TYPE" ]; then
    info "Bare-metal detected — no guest tools to install."
    return 0
  fi
  case "$VIRT_TYPE" in
    vmware)
      is_installed_apt open-vm-tools-desktop && { skip "VM Guest Tools (VMware)"; return 0; }
      dry_or_run "Installing open-vm-tools-desktop" sudo apt-get install -y -qq open-vm-tools-desktop
      ;;
    oracle|virtualbox)
      is_installed_apt virtualbox-guest-x11 && { skip "VM Guest Tools (VirtualBox)"; return 0; }
      dry_or_run "Installing VirtualBox guest additions" sudo apt-get install -y -qq virtualbox-guest-x11 virtualbox-guest-utils
      ;;
    kvm|qemu)
      is_installed_apt spice-vdagent && { skip "VM Guest Tools (QEMU/KVM)"; return 0; }
      dry_or_run "Installing spice-vdagent qemu-guest-agent" sudo apt-get install -y -qq spice-vdagent qemu-guest-agent
      ;;
    *)
      warn "Hypervisor '${VIRT_TYPE}' detected but no guest-tools mapping known — skipping."
      ;;
  esac
}

TOOL_NAME[disable_power_mgmt]="Disable Power Management"
TOOL_DESC[disable_power_mgmt]="Disables screen blanking/suspend/lock on GNOME or XFCE — keeps long-running engagement sessions from locking the screen."
install_disable_power_mgmt() {
  local detect_xfce detect_gnome detected_env=""
  detect_xfce=$(ps -e | grep -c -E '^.* xfce4-session$' || true)
  detect_gnome=$(ps -e | grep -c -E '^.* gnome-session-*' || true)
  [ "$detect_gnome" -ne 0 ] && detected_env="GNOME"
  [ "$detect_xfce" -ne 0 ] && detected_env="XFCE"

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would disable power management for detected DE: ${detected_env:-none detected}"
    return 0
  fi

  touch "$HOME/.hushlogin"

  case "$detected_env" in
    GNOME)
      step "GNOME detected — disabling power savings"
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-timeout 0
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type nothing
      gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-timeout 0
      gsettings set org.gnome.settings-daemon.plugins.power power-button-action nothing
      gsettings set org.gnome.settings-daemon.plugins.power idle-brightness 0
      gsettings set org.gnome.desktop.session idle-delay 0
      gsettings set org.gnome.desktop.screensaver lock-enabled false
      info "GNOME power management disabled."
      ;;
    XFCE)
      step "XFCE detected — disabling power management"
      local xfce_conf_dir="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
      local output_file="${xfce_conf_dir}/xfce4-power-manager.xml"
      mkdir -p "$xfce_conf_dir"
      cat > "$output_file" << 'XFCE_EOF'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfce4-power-manager" version="1.0">
  <property name="xfce4-power-manager" type="empty">
    <property name="power-button-action" type="empty"/>
    <property name="show-panel-label" type="empty"/>
    <property name="show-tray-icon" type="bool" value="false"/>
    <property name="lock-screen-suspend-hibernate" type="bool" value="false"/>
    <property name="logind-handle-lid-switch" type="bool" value="false"/>
    <property name="blank-on-ac" type="int" value="0"/>
    <property name="dpms-on-ac-sleep" type="uint" value="0"/>
    <property name="dpms-on-ac-off" type="uint" value="0"/>
  <property name="dpms-enabled" type="bool" value="false"/>
  </property>
</channel>
XFCE_EOF
      info "XFCE power management disabled."
      ;;
    *)
      warn "Couldn't detect GNOME or XFCE session — skipping power management changes."
      ;;
  esac
}

TOOL_NAME[silence_pcbeep]="Silence PC Speaker"
TOOL_DESC[silence_pcbeep]="Blacklists the pcspkr kernel module so terminal bells stop making noise."
TOOL_CHECK[silence_pcbeep]="file:/etc/modprobe.d/nobeep.conf"
install_silence_pcbeep() {
  is_installed_file "/etc/modprobe.d/nobeep.conf" && { skip "Silence PC Speaker"; return 0; }
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would write 'blacklist pcspkr' to /etc/modprobe.d/nobeep.conf"
  else
    echo "blacklist pcspkr" | sudo tee /etc/modprobe.d/nobeep.conf > /dev/null
    info "Terminal beep silenced (/etc/modprobe.d/nobeep.conf)"
  fi
}
```

**Callouts:**

- These three aren't tool *installs* in the usual sense — they're system
  tweaks, ported from a sibling script (`pimpmykali`) and scoped down to
  just the VM/bare-metal-relevant subset.
- `install_vm_guest_tools` reuses `$VIRT_TYPE` (set once, at script
  startup, by `detect_virt` in section 2) rather than re-running
  `systemd-detect-virt` itself.
- `install_disable_power_mgmt` detects the desktop environment by grepping
  running processes for a session manager (`gnome-session-*` /
  `xfce4-session`), then uses `gsettings` (GNOME) or hand-writes an XFCE
  XML config file directly — there's no CLI equivalent of `gsettings` for
  XFCE, so this is the standard way to script XFCE preferences.

### OSINT (`osint`)

```bash
TOOL_NAME[theharvester]="theHarvester"
TOOL_DESC[theharvester]="Email/subdomain/employee-name recon aggregator across search engines and public APIs."
TOOL_CHECK[theharvester]="apt:theharvester"
install_theharvester() {
  is_installed_apt theharvester && { skip "theHarvester"; return 0; }
  dry_or_run "Installing theharvester" sudo apt-get install -y -qq theharvester
}

TOOL_NAME[spiderfoot]="SpiderFoot"
TOOL_DESC[spiderfoot]="Automated OSINT with 200+ modules and a local web UI for pivoting through results."
TOOL_CHECK[spiderfoot]="apt:spiderfoot"
install_spiderfoot() {
  is_installed_apt spiderfoot && { skip "SpiderFoot"; return 0; }
  dry_or_run "Installing spiderfoot" sudo apt-get install -y -qq spiderfoot
  info "Launch with: spiderfoot -l 127.0.0.1:5001 (web UI)"
}

TOOL_NAME[amass]="Amass"
TOOL_DESC[amass]="OWASP subdomain enumeration and external attack-surface mapping."
TOOL_CHECK[amass]="apt:amass"
install_amass() {
  is_installed_apt amass && { skip "Amass"; return 0; }
  dry_or_run "Installing amass" sudo apt-get install -y -qq amass
}

TOOL_NAME[sherlock]="Sherlock"
TOOL_DESC[sherlock]="Username enumeration across hundreds of social platforms."
TOOL_CHECK[sherlock]="pipx:sherlock-project cmd:sherlock"
install_sherlock() {
  is_installed_pipx sherlock-project && { skip "Sherlock"; return 0; }
  is_installed_cmd sherlock && { skip "Sherlock"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Sherlock via pipx" pipx install sherlock-project
}

TOOL_NAME[maigret]="Maigret"
TOOL_DESC[maigret]="Deeper username OSINT than Sherlock — 200+ sites plus profile-detail parsing/report generation."
TOOL_CHECK[maigret]="pipx:maigret"
install_maigret() {
  is_installed_pipx maigret && { skip "Maigret"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Maigret via pipx" pipx install maigret
}

TOOL_NAME[ghunt]="GHunt"
TOOL_DESC[ghunt]="Google account OSINT — Gaia ID resolution, Calendar, Maps reviews, and other exposed Google account artifacts."
TOOL_CHECK[ghunt]="pipx:ghunt"
install_ghunt() {
  is_installed_pipx ghunt && { skip "GHunt"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing GHunt via pipx" pipx install ghunt
  info "Run 'ghunt login' once to authenticate before using its lookup commands."
}

TOOL_NAME[recon_ng]="Recon-ng"
TOOL_DESC[recon_ng]="Modular web recon framework — Metasploit-style workspace with dozens of API-backed recon modules."
TOOL_CHECK[recon_ng]="apt:recon-ng"
install_recon_ng() {
  is_installed_apt recon-ng && { skip "Recon-ng"; return 0; }
  dry_or_run "Installing recon-ng" sudo apt-get install -y -qq recon-ng
}

TOOL_NAME[dnsrecon]="dnsrecon"
TOOL_DESC[dnsrecon]="DNS enumeration — records, zone transfers, subdomain brute-forcing, SRV/reverse lookups."
TOOL_CHECK[dnsrecon]="apt:dnsrecon"
install_dnsrecon() {
  is_installed_apt dnsrecon && { skip "dnsrecon"; return 0; }
  dry_or_run "Installing dnsrecon" sudo apt-get install -y -qq dnsrecon
}

TOOL_NAME[sublist3r]="Sublist3r"
TOOL_DESC[sublist3r]="Subdomain enumeration aggregating multiple search engines and DNS sources."
TOOL_CHECK[sublist3r]="apt:sublist3r"
install_sublist3r() {
  is_installed_apt sublist3r && { skip "Sublist3r"; return 0; }
  dry_or_run "Installing sublist3r" sudo apt-get install -y -qq sublist3r
}

TOOL_NAME[metagoofil]="Metagoofil"
TOOL_DESC[metagoofil]="Harvests public documents (pdf/doc/xls/etc.) from a domain and extracts metadata (authors, software, paths)."
TOOL_CHECK[metagoofil]="apt:metagoofil"
install_metagoofil() {
  is_installed_apt metagoofil && { skip "Metagoofil"; return 0; }
  dry_or_run "Installing metagoofil" sudo apt-get install -y -qq metagoofil
}

TOOL_NAME[exiftool]="ExifTool"
TOOL_DESC[exiftool]="Reads/strips metadata from images and documents — GPS coordinates, authorship, software versions, device info."
TOOL_CHECK[exiftool]="cmd:exiftool"
install_exiftool() {
  is_installed_cmd exiftool && { skip "ExifTool"; return 0; }
  dry_or_run "Installing exiftool" sudo apt-get install -y -qq libimage-exiftool-perl
}

TOOL_NAME[holehe]="Holehe"
TOOL_DESC[holehe]="Checks an email address against 120+ sites' password-reset/signup flows to find where it's registered."
TOOL_CHECK[holehe]="pipx:holehe"
install_holehe() {
  is_installed_pipx holehe && { skip "Holehe"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Holehe via pipx" pipx install holehe
}

TOOL_NAME[h8mail]="h8mail"
TOOL_DESC[h8mail]="Email breach/OSINT hunting across breach-data sources (local + API-backed, incl. HaveIBeenPwned)."
TOOL_CHECK[h8mail]="pipx:h8mail"
install_h8mail() {
  is_installed_pipx h8mail && { skip "h8mail"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing h8mail via pipx" pipx install h8mail
}

TOOL_NAME[shodan_cli]="Shodan CLI"
TOOL_DESC[shodan_cli]="Command-line client for Shodan's internet-wide device/service search — quick exposure checks by IP/org/query."
TOOL_CHECK[shodan_cli]="pipx:shodan"
install_shodan_cli() {
  is_installed_pipx shodan && { skip "Shodan CLI"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Shodan CLI via pipx" pipx install shodan
  info "Run 'shodan init <API_KEY>' once (free account at shodan.io) before using lookups."
}
```

**Callout (from hands-on testing on this machine, not just reading the
code):** `spiderfoot` is apt-only with **no fallback**. `apt-cache policy
spiderfoot` on this Parrot 7.2 box returns an empty candidate — the
package genuinely isn't in Parrot's repos (unlike `bloodhound`, it has no
docker-compose-style fallback path coded in). Installing it here fails at
the `apt-get install` step with "Unable to locate package." This is a real
Kali-vs-Parrot gap in the script, just not one that's been patched yet
(unlike the `bloodhound`/shell-prompt gaps, which have handling/fixes).
`shodan_cli`/`ghunt` both need a one-time manual auth step after install
(`shodan init`/`ghunt login`) — printed via `info` right after the pipx
install.

### Web App Pentesting (`webapp`)

```bash
TOOL_NAME[burpsuite]="Burp Suite Community"
TOOL_DESC[burpsuite]="Industry-standard intercepting proxy for manual and semi-automated web app testing."
TOOL_CHECK[burpsuite]="apt:burpsuite"
install_burpsuite() {
  is_installed_apt burpsuite && { skip "Burp Suite Community"; return 0; }
  dry_or_run "Installing burpsuite" sudo apt-get install -y -qq burpsuite
}

TOOL_NAME[ffuf]="ffuf"
TOOL_DESC[ffuf]="Fast Go-based fuzzer — directories, parameters, headers, vhosts, not just paths."
TOOL_CHECK[ffuf]="apt:ffuf"
install_ffuf() {
  is_installed_apt ffuf && { skip "ffuf"; return 0; }
  dry_or_run "Installing ffuf" sudo apt-get install -y -qq ffuf
}

TOOL_NAME[sqlmap]="sqlmap"
TOOL_DESC[sqlmap]="SQL injection detection and exploitation automation."
TOOL_CHECK[sqlmap]="apt:sqlmap"
install_sqlmap() {
  is_installed_apt sqlmap && { skip "sqlmap"; return 0; }
  dry_or_run "Installing sqlmap" sudo apt-get install -y -qq sqlmap
}

TOOL_NAME[nuclei]="Nuclei"
TOOL_DESC[nuclei]="Template-driven vulnerability scanner (ProjectDiscovery) with a huge community template library."
TOOL_CHECK[nuclei]="apt:nuclei"
install_nuclei() {
  is_installed_apt nuclei && { skip "Nuclei"; return 0; }
  dry_or_run "Installing nuclei" sudo apt-get install -y -qq nuclei
  dry_or_run "Updating nuclei templates" nuclei -update-templates
}

TOOL_NAME[feroxbuster]="feroxbuster"
TOOL_DESC[feroxbuster]="Recursive content discovery, faster than dirsearch on large directory trees."
TOOL_CHECK[feroxbuster]="apt:feroxbuster"
install_feroxbuster() {
  is_installed_apt feroxbuster && { skip "feroxbuster"; return 0; }
  dry_or_run "Installing feroxbuster" sudo apt-get install -y -qq feroxbuster
}

TOOL_NAME[wpscan]="WPScan"
TOOL_DESC[wpscan]="WordPress-specific vulnerability, plugin, and user enumeration scanner."
TOOL_CHECK[wpscan]="apt:wpscan"
install_wpscan() {
  is_installed_apt wpscan && { skip "WPScan"; return 0; }
  dry_or_run "Installing wpscan" sudo apt-get install -y -qq wpscan
  info "Free-tier vuln data needs a WPVDB API token — set one with: wpscan --api-token <token>"
}

TOOL_NAME[nikto]="Nikto"
TOOL_DESC[nikto]="Classic web server scanner — dangerous files, outdated software, default content, misconfigurations."
TOOL_CHECK[nikto]="apt:nikto"
install_nikto() {
  is_installed_apt nikto && { skip "Nikto"; return 0; }
  dry_or_run "Installing nikto" sudo apt-get install -y -qq nikto
}

TOOL_NAME[wfuzz]="wfuzz"
TOOL_DESC[wfuzz]="Veteran web fuzzer — payload injection into any part of a request (URL, headers, POST body, cookies)."
TOOL_CHECK[wfuzz]="apt:wfuzz"
install_wfuzz() {
  is_installed_apt wfuzz && { skip "wfuzz"; return 0; }
  dry_or_run "Installing wfuzz" sudo apt-get install -y -qq wfuzz
}

TOOL_NAME[whatweb]="WhatWeb"
TOOL_DESC[whatweb]="Web technology fingerprinting — CMS, frameworks, JS libraries, server software, version leaks."
TOOL_CHECK[whatweb]="apt:whatweb"
install_whatweb() {
  is_installed_apt whatweb && { skip "WhatWeb"; return 0; }
  dry_or_run "Installing whatweb" sudo apt-get install -y -qq whatweb
}

TOOL_NAME[testssl]="testssl.sh"
TOOL_DESC[testssl]="TLS/SSL configuration scanner — protocol/cipher weaknesses, cert issues, known vulns (Heartbleed, etc.)."
TOOL_CHECK[testssl]="apt:testssl.sh"
install_testssl() {
  is_installed_apt testssl.sh && { skip "testssl.sh"; return 0; }
  dry_or_run "Installing testssl.sh" sudo apt-get install -y -qq testssl.sh
}

TOOL_NAME[commix]="Commix"
TOOL_DESC[commix]="Automated OS command injection detection and exploitation."
TOOL_CHECK[commix]="apt:commix"
install_commix() {
  is_installed_apt commix && { skip "Commix"; return 0; }
  dry_or_run "Installing commix" sudo apt-get install -y -qq commix
}

TOOL_NAME[arjun]="Arjun"
TOOL_DESC[arjun]="HTTP parameter discovery — finds hidden GET/POST/JSON parameters an app accepts but doesn't document."
TOOL_CHECK[arjun]="pipx:arjun"
install_arjun() {
  is_installed_pipx arjun && { skip "Arjun"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Arjun via pipx" pipx install arjun
}

TOOL_NAME[jwt_tool]="jwt_tool"
TOOL_DESC[jwt_tool]="JWT security testing — signature tampering, alg-confusion, known-key/weak-secret cracking, claim fuzzing."
TOOL_CHECK[jwt_tool]="file:$TOOLS_DIR/jwt_tool/venv"
install_jwt_tool() {
  is_installed_file "$TOOLS_DIR/jwt_tool/venv" && { skip "jwt_tool"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning jwt_tool" git clone --quiet https://github.com/ticarpi/jwt_tool.git "$TOOLS_DIR/jwt_tool"
  dry_or_run "Creating venv for jwt_tool" python3 -m venv "$TOOLS_DIR/jwt_tool/venv"
  dry_or_run "Installing jwt_tool requirements" bash -c \
    "'$TOOLS_DIR/jwt_tool/venv/bin/pip' install -q -r '$TOOLS_DIR/jwt_tool/requirements.txt'"
  dry_or_run "Making jwt_tool.py executable" chmod +x "$TOOLS_DIR/jwt_tool/jwt_tool.py"
  info "Run via: $TOOLS_DIR/jwt_tool/venv/bin/python $TOOLS_DIR/jwt_tool/jwt_tool.py"
}

TOOL_NAME[xsstrike]="XSStrike"
TOOL_DESC[xsstrike]="Advanced XSS detection — context-aware payload generation, DOM analysis, WAF fingerprinting/bypass."
TOOL_CHECK[xsstrike]="file:$TOOLS_DIR/XSStrike/venv"
install_xsstrike() {
  is_installed_file "$TOOLS_DIR/XSStrike/venv" && { skip "XSStrike"; return 0; }
  check_tool git git
  ensure_dir "$TOOLS_DIR"
  dry_or_run "Cloning XSStrike" git clone --quiet https://github.com/s0md3v/XSStrike.git "$TOOLS_DIR/XSStrike"
  dry_or_run "Creating venv for XSStrike" python3 -m venv "$TOOLS_DIR/XSStrike/venv"
  dry_or_run "Installing XSStrike requirements" bash -c \
    "'$TOOLS_DIR/XSStrike/venv/bin/pip' install -q -r '$TOOLS_DIR/XSStrike/requirements.txt'"
  info "Run via: $TOOLS_DIR/XSStrike/venv/bin/python $TOOLS_DIR/XSStrike/xsstrike.py"
}
```

**Callout:** `install_nuclei` is the only apt-based tool that runs a
second command after installing the package itself
(`nuclei -update-templates`) — the package ships the scanner binary but
not its vulnerability template library, which nuclei needs pulled
separately before it's useful.

---

## 9. Shell setup — Exegol-style zsh

This is the `./redforge shell` command — the part this documentation set
was originally written to explain in depth.

```bash
preflight_shell() {
  step "Checking shell dependencies..."
  check_tool zsh zsh
  check_tool fzf fzf
  check_pkg zsh-autosuggestions
  check_pkg zsh-syntax-highlighting
}

is_shell_configured() {
  local file="$1"
  [ -f "$file" ] && grep -qF "# pimpmypentest-exegol-prompt-start" "$file"
}

shell_preview() {
  echo -e "${CYAN}This will set up:${NC}"
  echo -e "  ${GREEN}•${NC} zsh-autosuggestions — ghost-text suggests a full past command as you type"
  echo -e "  ${GREEN}•${NC} zsh-syntax-highlighting — commands turn green/red as valid/invalid while you type"
  echo -e "  ${GREEN}•${NC} fzf — Ctrl+R fuzzy history search, Ctrl+T fuzzy file search"
  echo -e "  ${GREEN}•${NC} Tuned history — 50k entries, shared across terminals, deduped, saved immediately"
  echo -e "  ${GREEN}•${NC} An Exegol-inspired two-line prompt with a live Python venv indicator"
  echo ""
  echo -e "${DIM}Example — after you've run a full netexec command once, typing 'netexec' again:${NC}"
  echo ""
  echo -e "  ${RED}┌──(${GREEN}you${RED}💀${GREEN}$(hostname)${RED})-[${NC}~/engagements/acme${RED}]${NC}"
  echo -e "  ${RED}└─\$${NC} netexec ${DIM}smb 192.168.19.10 -u 'user1' -p 'password1' --shares${NC}"
  echo -e "        ${DIM}^-- ghosted in gray; press -> or End to accept it${NC}"
  echo ""
  echo -e "${DIM}With a Python venv active, the top separator shows it live:${NC}"
  echo -e "  ${RED}┌─${YELLOW}.venv${RED}─(${GREEN}you${RED}💀${GREEN}$(hostname)${RED})-[${NC}~/engagements/acme${RED}]${NC}"
  echo ""
  echo -e "${DIM}Note: it only ghosts commands you've already run at least once — nothing to${NC}"
  echo -e "${DIM}suggest on a brand-new command until history has it.${NC}"
  echo ""
}

replace_block() {
  local file="$1" name="$2"
  local start="# pimpmypentest-${name}-start"
  local end="# pimpmypentest-${name}-end"

  if grep -qF "$start" "$file"; then
    step "Refreshing existing '${name}' block in $(basename "$file")..."
    sed -i "\|${start}|,\|${end}|d" "$file"
  fi

  cat >> "$file"
}

migrate_legacy_block() {
  local file="$1" name="$2" end_pattern="$3"
  local legacy_marker="# pimpmypentest-${name}"
  local new_marker="# pimpmypentest-${name}-start"

  if grep -qxF "$legacy_marker" "$file" && ! grep -qF "$new_marker" "$file"; then
    warn "Found an old-style '${name}' block from a previous shell-setup run (pre-dates auto-refresh support)."
    read -rp "$(echo -e "${CYAN}?${NC} Remove the old '${name}' block so the current version can be installed cleanly? [Y/n]: ")" confirm
    if [[ ! "$confirm" =~ ^[Nn]$ ]]; then
      sed -i "/^${legacy_marker}\$/,/${end_pattern}/d" "$file"
      info "Removed old '${name}' block."
    else
      warn "Keeping the old '${name}' block. A new one will be appended alongside it — you'll likely end up with two overlapping blocks. Clean up the old one manually when convenient."
    fi
  fi
}
```

**What it does:**

- `preflight_shell` installs the four dependencies the setup needs before
  it touches `~/.zshrc`: `zsh` and `fzf` (checked as commands on `$PATH`),
  and the two zsh plugins (checked as apt packages, since they install
  `.zsh` files under `/usr/share/`, not a binary).
- `is_shell_configured` decides "has this already run before?" by checking
  for one single marker (the end of the prompt block) rather than
  re-checking every individual piece — that marker is only ever written
  once the *entire* setup finishes successfully, so its presence is a
  reliable signal.
- `replace_block file name` is the idempotency mechanism: it's called with
  a heredoc piped into it (`replace_block "$zshrc" "history-tuning" << 'EOF' ... EOF`),
  and before appending that heredoc's content, it deletes any *existing*
  `# pimpmypentest-<name>-start` … `-end` range with `sed -i`. That's what
  makes running `./redforge shell` a second time safe — it replaces its
  own blocks in place instead of duplicating them.
- `migrate_legacy_block` is one-time cleanup logic for a pre-marker-pair
  era of this script (a single bare comment line, no start/end pair). It
  asks before touching anything; declining leaves the old block in place
  (a new one gets appended anyway, so you may end up with two overlapping
  blocks to clean up by hand — the warning says as much).

```bash
cmd_shell() {
  banner

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would install/configure zsh, fzf, zsh-autosuggestions, zsh-syntax-highlighting, tune ~/.zsh_history, write an Exegol-style prompt into ~/.zshrc, and optionally set zsh as the default shell."
    return 0
  fi

  local zshrc="$HOME/.zshrc"

  if is_shell_configured "$zshrc"; then
    skip "Exegol-style shell setup"
    read -rp "$(echo -e "${CYAN}?${NC} Already configured — refresh it anyway (e.g. after a script update)? [y/N]: ")" refresh
    [[ "$refresh" =~ ^[Yy]$ ]] || return 0
  else
    echo ""
    shell_preview
    read -rp "$(echo -e "${CYAN}?${NC} Install this shell setup? [Y/n]: ")" confirm
    if [[ "$confirm" =~ ^[Nn]$ ]]; then
      warn "Skipped — no changes made."
      return 0
    fi
  fi

  preflight_shell

  local current_shell
  current_shell="$(getent passwd "$(whoami)" | cut -d: -f7)"

  if [ ! -f "$zshrc" ]; then
    warn "No ~/.zshrc found yet — creating one."
    touch "$zshrc"
  fi

  run_step "Backing up ~/.zshrc" cp "$zshrc" "${zshrc}.bak.$(date +%s%N)"

  migrate_legacy_block "$zshrc" "history-tuning" "^ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE=.fg=8.\$"
  migrate_legacy_block "$zshrc" "exegol-prompt" "%f .\$"

  local autosuggest_path="/usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
  local highlight_path="/usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"

  if [ -f "$autosuggest_path" ] && ! grep -q "zsh-autosuggestions.zsh" "$zshrc"; then
    echo "source ${autosuggest_path}" >> "$zshrc"
    info "Wired in zsh-autosuggestions (ghost-text suggestions as you type)"
  fi

  if [ -f "$highlight_path" ] && ! grep -q "zsh-syntax-highlighting.zsh" "$zshrc"; then
    echo "source ${highlight_path}" >> "$zshrc"
    info "Wired in zsh-syntax-highlighting (commands color as valid/invalid while typing)"
  fi

  replace_block "$zshrc" "history-tuning" << 'HISTORY_EOF'

# pimpmypentest-history-tuning-start
HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt EXTENDED_HISTORY       # store timestamps
setopt INC_APPEND_HISTORY     # write to history file immediately, not just on shell exit
setopt SHARE_HISTORY          # share history across all open terminal sessions
setopt HIST_IGNORE_ALL_DUPS   # a re-run command moves to the end instead of duplicating
setopt HIST_FIND_NO_DUPS      # skip duplicates when searching (Ctrl+R)
setopt HIST_REDUCE_BLANKS     # trim extra whitespace before saving
setopt HIST_IGNORE_SPACE      # commands starting with a space aren't saved (quick throwaway commands)

ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
# pimpmypentest-history-tuning-end
HISTORY_EOF
  info "Tuned zsh history (50k entries, shared across sessions, deduped)"
  info "Set autosuggestion strategy to history-first, completion-fallback"

  if command -v fzf &>/dev/null; then
    if fzf --zsh > /dev/null 2>&1; then
      if ! grep -q "fzf --zsh" "$zshrc"; then
        echo '[ -n "$(command -v fzf)" ] && eval "$(fzf --zsh)"' >> "$zshrc"
        info "Wired in fzf (Ctrl+R fuzzy history, Ctrl+T fuzzy file search)"
      fi
    else
      local fzf_bindings="/usr/share/doc/fzf/examples/key-bindings.zsh"
      local fzf_completion="/usr/share/doc/fzf/examples/completion.zsh"
      if [ -f "$fzf_bindings" ] && ! grep -q "fzf/examples/key-bindings.zsh" "$zshrc"; then
        echo "source ${fzf_bindings}" >> "$zshrc"
      fi
      if [ -f "$fzf_completion" ] && ! grep -q "fzf/examples/completion.zsh" "$zshrc"; then
        echo "source ${fzf_completion}" >> "$zshrc"
      fi
      info "Wired in fzf (older package layout, using shipped example scripts)"
    fi
  fi

  replace_block "$zshrc" "exegol-prompt" << 'PROMPT_EOF'

# pimpmypentest-exegol-prompt-start
# Debian/Parrot's default ~/.zshrc calls `promptinit; prompt adam1`,
# which installs a precmd hook that rewrites PROMPT before every
# render — silently overwriting the static PROMPT set below. `prompt
# off` unregisters that hook (a no-op if no zsh prompt theme is
# active, e.g. on Kali, so this is safe either way).
autoload -Uz promptinit && promptinit
prompt off 2>/dev/null
autoload -Uz colors && colors
setopt PROMPT_SUBST

pmp_venv_segment() {
  if [[ -n "${VIRTUAL_ENV:-}" ]]; then
    echo "─%F{yellow}%B$(basename "$VIRTUAL_ENV")%b%F{red}─"
  else
    echo "──"
  fi
}

PROMPT='%F{red}┌$(pmp_venv_segment)(%F{green}%B%n%b%F{red}💀%F{green}%B%m%b%F{red})-[%F{white}%~%F{red}]
%F{red}└─%F{red}%B$%b%f '
# pimpmypentest-exegol-prompt-end
PROMPT_EOF
  info "Set an Exegol-inspired two-line prompt (skull separator, path on line 1, prompt on line 2)"
  info "Wired in a live venv indicator in the top-line separator — shows as ┌─.venv─(...) when active, ┌──(...) when not"

  echo ""
  if [ "$current_shell" != "$(command -v zsh)" ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Current login shell is '${current_shell}'. Set zsh as default? [Y/n]: ")" setshell
    if [[ ! "$setshell" =~ ^[Nn]$ ]]; then
      step "Setting zsh as default shell — sudo may prompt for your password:"
      if sudo chsh -s "$(command -v zsh)" "$(whoami)"; then
        info "Default shell set to zsh."
      else
        warn "Could not set zsh as default shell. Run this yourself later: sudo chsh -s $(command -v zsh) $(whoami)"
      fi
    fi
  else
    info "zsh is already your default shell."
  fi

  echo ""
  info "Shell setup complete. Run 'zsh' now or log out/in to see it in action."
  info "Type a command you've run before to see it ghosted in gray; -> or End to accept."
  info "Ctrl+R fuzzy-searches history; new commands only ghost after they've been run once."
  info "Re-run './redforge shell' any time — managed blocks always refresh cleanly."
  info "Interchangeable with 'pimpmypentest shell' — both manage the exact same ~/.zshrc blocks."
  info "If anything breaks, './redforge shell restore' rolls ~/.zshrc back to a pre-change backup."
}
```

**What it does, step by step:**

1. In dry-run mode it just prints a one-line summary and returns — no
   `~/.zshrc` inspection at all.
2. `is_shell_configured` decides whether this is a first-time install
   (shows `shell_preview` and asks Y/n to proceed) or a refresh (asks
   whether to re-run anyway).
3. `preflight_shell` installs zsh/fzf/the two plugins if missing.
4. `getent passwd "$(whoami)" | cut -d: -f7` reads the current login
   shell straight from `/etc/passwd` (field 7) — this is how it later
   decides whether to offer `chsh`.
5. **Every run backs up `~/.zshrc` first**, to
   `${zshrc}.bak.$(date +%s%N)` (nanosecond-precision timestamp, so two
   runs seconds apart never collide) — this is what `shell restore`
   (below) reads back from.
6. `migrate_legacy_block` runs for both managed blocks, handling any
   pre-marker-pair leftovers before the fresh versions get written.
7. The plugin `source` lines are added directly with `echo >>` (guarded by
   `grep -q` so they're never duplicated) rather than through
   `replace_block`, since they're single lines, not a whole block.
8. `replace_block` writes the **history-tuning** block: 50k-entry shared
   history, several `setopt HIST_*` behaviors (dedup, no-space-prefixed
   commands, immediate write), and sets
   `ZSH_AUTOSUGGEST_STRATEGY=(history completion)` — try an exact history
   match first, fall back to normal completion-based suggestion.
9. fzf gets wired in two different ways depending on the installed
   package's layout: modern fzf ships its own `--zsh` flag that prints the
   right init code (`fzf --zsh > /dev/null 2>&1` as a *feature probe*, not
   just a functionality check); older packaging instead ships example
   `.zsh` files under `/usr/share/doc/fzf/examples/` that get `source`d
   directly.
10. `replace_block` writes the **exegol-prompt** block — this is the part
    covered in depth by the fix below.
11. If the current login shell isn't zsh, it offers `sudo chsh -s`. Note
    the comment in the source about *why* this runs in the foreground
    instead of through `run_step`: `run_step` backgrounds the command and
    redraws a spinner over the same line every 100ms, which stomps on
    `sudo`'s password prompt and makes a correct password look like
    repeated "Sorry, try again."

### The Parrot prompt-theme bug and its fix

**Symptom observed on this machine:** the managed `exegol-prompt` block
was present in `~/.zshrc`, sourced with zero errors, and yet a brand-new
terminal still rendered the plain default prompt
(`user@host ~/path %`) instead of the intended two-line
`┌──(you💀host)-[path]` / `└─$` prompt. This reproduced on Parrot Security
but is reported not to happen on Kali.

**Root cause:** Parrot's default `~/.zshrc` (inherited from the Debian
shell skeleton, `/etc/skel/.zshrc`) runs:

```zsh
autoload -Uz promptinit
promptinit
prompt adam1
```

`prompt adam1` doesn't just assign `PROMPT` once. Zsh's built-in prompt
theme framework works by registering a **`precmd` hook** — a function zsh
re-invokes immediately before drawing *every single prompt*. Reading
`/usr/share/zsh/functions/Prompts/prompt_adam1_setup` directly confirms
this:

```zsh
prompt_adam1_setup () {
  ...
  add-zsh-hook precmd prompt_adam1_precmd
}

prompt_adam1_precmd () {
  ...
  PS1="$base_prompt$path_prompt %# $post_prompt"
  ...
}
```

`redforge shell` appends a static `PROMPT='...'` assignment near the
bottom of `~/.zshrc`. That line does execute at shell startup — but a
moment later, right before the first prompt is actually drawn,
`prompt_adam1_precmd` fires (because it's registered as a hook, not a
one-time assignment) and overwrites `PROMPT`/`PS1` right back to adam1's
version. File order is irrelevant once a hook is involved: the hook always
wins because it re-runs on *every* render, not just once at shell startup.
Kali's default `~/.zshrc` never calls `prompt adam1` in the first place, so
there's no such hook there to conflict with — which is exactly why the
same block "worked on Kali but not on Parrot."

**The fix**, added to the top of the `exegol-prompt` block:

```zsh
autoload -Uz promptinit && promptinit   # guarantee the `prompt` command exists
prompt off 2>/dev/null                  # unregister any active theme's precmd hook
```

`prompt off` is zsh's own built-in mechanism for deactivating whatever
theme is currently active — it's implemented by
`/usr/share/zsh/functions/Prompts/prompt_off_setup`, which resets `PS1`
directly and, critically, replaces whatever `precmd`/`preexec` hooks the
previous theme had registered. Running it right before the custom `PROMPT`
assignment guarantees nothing fires afterward to overwrite it.
`autoload -Uz promptinit && promptinit` is added immediately before it so
`prompt` is guaranteed to be a defined command even on a system where the
default `.zshrc` never called `promptinit` at all (a minimal Kali shell,
for instance) — in that case `prompt off` is simply a no-op, since there's
no active theme to turn off. That's what makes this safe to add
unconditionally to a block that runs on both distros.

**Verified fix, live, on this machine:** captured a real interactive
`zsh -i` session through a pty (`script`) both before and after the
change. Before: `a9u3ybacyb3r@parrot ~/Desktop %`. After:

```
┌──(a9u3ybacyb3r💀parrot)-[~/Desktop]
└─$
```

```bash
cmd_shell_restore() {
  banner

  local zshrc="$HOME/.zshrc"
  local backups=()
  while IFS= read -r -d '' f; do
    backups+=("$f")
  done < <(find "$HOME" -maxdepth 1 -name ".zshrc.bak.*" -print0 2>/dev/null | sort -zr)

  if [ ${#backups[@]} -eq 0 ]; then
    warn "No ~/.zshrc backups found (looked for ~/.zshrc.bak.*)."
    warn "A backup is only created the first time './redforge shell' runs."
    return 1
  fi

  echo -e "${CYAN}Available backups (newest first):${NC}\n"
  local i=1 f ts human
  for f in "${backups[@]}"; do
    ts="${f##*.bak.}"
    human="$(date -d "@${ts:0:10}" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "unknown time")"
    echo -e "  ${GREEN}${i})${NC} $(basename "$f")  ${DIM}(${human})${NC}"
    i=$((i+1))
  done
  echo -e "  ${YELLOW}Q)${NC} Cancel"
  echo ""

  read -rp "$(echo -e "${CYAN}?${NC} Restore which backup? [1-${#backups[@]}, default 1]: ")" choice
  if [[ "$choice" =~ ^[Qq]$ ]]; then
    warn "Cancelled — no changes made."
    return 0
  fi
  choice="${choice:-1}"

  if ! [[ "$choice" =~ ^[0-9]+$ ]] || [ "$choice" -lt 1 ] || [ "$choice" -gt "${#backups[@]}" ]; then
    error "Invalid choice."
    return 1
  fi

  local chosen="${backups[$((choice-1))]}"

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would restore $(basename "$chosen") over ~/.zshrc"
    return 0
  fi

  if [ -f "$zshrc" ]; then
    run_step "Snapshotting current ~/.zshrc before restore" cp "$zshrc" "${zshrc}.bak.$(date +%s%N)"
  fi

  run_step "Restoring $(basename "$chosen")" cp "$chosen" "$zshrc"
  info "Restored. Run 'zsh' now (or 'source ~/.zshrc' in an existing zsh session) to pick it up."
}
```

**What it does:** lists every `~/.zshrc.bak.*` file (newest first —
`find ... -print0 | sort -zr` on the null-separated list, which sorts
correctly since the timestamp suffix is numeric and fixed-width enough to
sort lexically same as numerically), lets you pick one by number
(defaulting to the newest if you just hit Enter), and restores it over the
live `~/.zshrc` — but not before snapshotting the *current* file first, so
even a restore has its own undo path.

---

## 10. Menu / dispatch

```bash
# Current output of `./redforge --help` (v3):

USAGE   ./redforge [command] [options]

GET STARTED
  (no command)                Interactive menu — just run it
  doctor                      Check distro (Kali/Parrot), Docker/Podman, key dependencies
  version                     Print the version
  list                        List all categories and tools with install status
  search <term>               Find a tool by name or description
  impacket                    Show installed Impacket versions (stable + latest) and newest on PyPI

INSTALL
  install <category>          Install every tool in a category
  install <category> <tool>   Install a single tool
  install-all                 Install everything

SHELL
  shell                       Configure Exegol-style zsh (autosuggestions, fzf, history, prompt)
  shell restore               Roll ~/.zshrc back to a backup taken before 'shell'

SYSTEM & VM SETUP
  newvm                       First-run: fix-missing + guest tools (+ optional root login)
  fix-missing                 Full-parity fixes (headers, tools, rockyou, go/pipx, grub, sources, smb, binfmt)
  maintenance [sub]           update | upgrade | autoremove | fixbroken | all (default: all)
  vm-tools                    Install hypervisor guest tools for the detected VM
  identity [stage]            New sudo user instead of kali/parrot + custom hostname (init | rename | cleanup | hostname | status)
  container [docker|podman|both]  Install a container engine (Docker and/or Podman) + compose
  mirror                      Fastest-Kali-mirror speedtest, then rewrite sources.list (on confirm)
  enable-root                 Opt-in, gated root-login enable (interactive only)

OPTIONS
  --dry-run                   Show what would run; change nothing
  --no-color                  No colors (also honours NO_COLOR; automatic when piped)
  --plain                     Skip the Rich interface, use simple text output
  --no-anim                   Disable animations
  -V, --version               Print the version
  -h, --help                  This help

MENU SHORTCUTS
  1-N pick a category · /term search · D doctor · ? help · Q quit

EXAMPLES
  ./redforge search kerberos
  ./redforge install ad impacket
  ./redforge --dry-run install-all

CATEGORIES
  osint        OSINT
  webapp       Web App Pentesting
  phishing     Phishing
  ad           Active Directory Tools
  privesc      Privilege Escalation
  cracking     Password Cracking
  c2           Command & Control / Shells
  pivot        Pivoting & Tunneling
  recon        Reconnaissance & Scanning
  web          Web & File Transfer
  winpostex    Windows Post-Exploitation Binaries
  cloud        Cloud (AWS)
  opsec        OPSEC
  system       System & Quality of Life
  optimize     System Optimization (VM/Bare-Metal)
```

**What it does:** `install_tool` is the single dispatch point that turns a
tool key like `naabu` into an actual function call — `"install_${key}"`
(bash indirection: build the function name as a string, then call it).
`install_category`/`install_everything` just loop over
`CATEGORY_TOOLS[cat]` / `CATEGORY_KEYS` calling `install_tool` for each
key, with a status line up front showing how many are already done.

```bash
category_menu() {
  local cat="$1"
  while true; do
    banner
    local cat_installed cat_total
    read -r cat_installed cat_total < <(category_status_counts "$cat")
    echo -e "${CYAN}${CATEGORY_LABEL[$cat]}${NC} ${DIM}(${cat_installed}/${cat_total} already installed)${NC}\n"
    local i=1
    local keys=(${CATEGORY_TOOLS[$cat]})
    for key in "${keys[@]}"; do
      echo -e "  ${GREEN}${i})${NC} ${TOOL_NAME[$key]} $(tool_status_badge "$key")"
      echo -e "     ${DIM}${TOOL_DESC[$key]}${NC}"
      i=$((i+1))
    done
    echo ""
    echo -e "  ${YELLOW}A)${NC} Install ALL tools in this category"
    echo -e "  ${YELLOW}B)${NC} Back to categories"
    echo ""
    read -rp "$(echo -e "${CYAN}?${NC} Choice: ")" choice

    case "$choice" in
      [Bb]) return ;;
      [Aa])
        read -rp "$(echo -e "${CYAN}?${NC} Install all ${#keys[@]} tools in '${CATEGORY_LABEL[$cat]}'? (${cat_installed} already installed, $((cat_total - cat_installed)) to install) [y/N]: ")" confirm
        [[ "$confirm" =~ ^[Yy]$ ]] && install_category "$cat"
        read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _
        ;;
      ''|*[!0-9]*)
        warn "Invalid choice."
        sleep 1
        ;;
      *)
        if [ "$choice" -ge 1 ] && [ "$choice" -le "${#keys[@]}" ]; then
          local key="${keys[$((choice-1))]}"
          install_tool "$key"
          read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _
        else
          warn "Invalid choice."
          sleep 1
        fi
        ;;
    esac
  done
}

main_menu() {
  while true; do
    banner
    echo -e "${CYAN}CATEGORIES${NC}\n"
    local i=1
    for cat in "${CATEGORY_KEYS[@]}"; do
      local cat_installed cat_total
      read -r cat_installed cat_total < <(category_status_counts "$cat")
      echo -e "  ${GREEN}${i})${NC} ${CATEGORY_LABEL[$cat]} ${DIM}(${cat_total} tools, ${cat_installed} installed)${NC}"
      i=$((i+1))
    done
    echo ""
    echo -e "  ${YELLOW}A)${NC} Install EVERYTHING (all categories)"
    echo -e "  ${YELLOW}S)${NC} Configure shell (Exegol-style zsh)"
    echo -e "  ${YELLOW}R)${NC} Restore ~/.zshrc from a shell-setup backup"
    echo -e "  ${YELLOW}Q)${NC} Quit"
    echo ""
    read -rp "$(echo -e "${CYAN}?${NC} Choice: ")" choice

    case "$choice" in
      [Qq]) echo "Bye."; exit 0 ;;
      [Ss])
        cmd_shell
        read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _
        ;;
      [Rr])
        cmd_shell_restore
        read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _
        ;;
      [Aa])
        local g_installed g_total
        read -r g_installed g_total < <(all_status_counts)
        read -rp "$(echo -e "${CYAN}?${NC} Install EVERY tool in EVERY category? (${g_installed}/${g_total} already installed) This takes a while. [y/N]: ")" confirm
        [[ "$confirm" =~ ^[Yy]$ ]] && install_everything
        read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _
        ;;
      ''|*[!0-9]*)
        warn "Invalid choice."
        sleep 1
        ;;
      *)
        if [ "$choice" -ge 1 ] && [ "$choice" -le "${#CATEGORY_KEYS[@]}" ]; then
          category_menu "${CATEGORY_KEYS[$((choice-1))]}"
        else
          warn "Invalid choice."
          sleep 1
        fi
        ;;
    esac
  done
}
```

**What it does:** both menus are `while true` loops that redraw the
`banner` + a numbered list every iteration, `read -rp` one line of input,
then `case`-match it — a number picks an item (tool in `category_menu`,
category in `main_menu`), a letter triggers an action (`A` = install
everything shown, `Q`/`B` = quit/back), anything else is treated as
invalid with a 1-second pause before redrawing. Destructive/expensive
actions (`A` in both menus) always go through a `[y/N]` confirm prompt
first — nothing in either menu installs anything on a bare Enter press.

```bash
detect_distro
detect_virt

ARGS=()
for arg in "$@"; do
  if [ "$arg" = "--dry-run" ]; then
    DRY_RUN=true
  else
    ARGS+=("$arg")
  fi
done
set -- "${ARGS[@]:-}"

case "${1:-menu}" in
  menu|"") main_menu ;;
  list) list_all ;;
  install-all)
    banner
    install_everything ;;
  install)
    banner
    if [ -z "${2:-}" ]; then
      error "Usage: install <category> [tool]"
      exit 1
    fi
    if [ -n "${3:-}" ]; then
      install_tool "$3"
    else
      install_category "$2"
    fi
    ;;
  shell)
    case "${2:-}" in
      restore) cmd_shell_restore ;;
      "") cmd_shell ;;
      *)
        error "Usage: ./redforge shell [restore]"
        exit 1
        ;;
    esac
    ;;
  help|-h|--help) cmd_help ;;
  *)
    error "Unknown command: $1"
    cmd_help
    exit 1
    ;;
esac
```

**What it does — this is the very bottom of the file, the actual entry
point:**

1. Runs distro/virt detection once, unconditionally, before anything else.
2. Strips `--dry-run` out of the argument list wherever it appears (not
   just as `$1`) and sets `DRY_RUN=true` if found, then reassigns the
   remaining args back to `$1 $2 ...` via `set --`. This is why
   `--dry-run` can appear before *or* after the subcommand
   (`./redforge --dry-run install osint spiderfoot` and
   `./redforge install osint spiderfoot --dry-run` both work).
3. The final `case "${1:-menu}"` is the command router: no argument (or
   the literal word `menu`) launches the interactive `main_menu`; every
   other subcommand (`list`, `install-all`, `install <cat> [tool]`,
   `shell [restore]`, `help`) maps to exactly the function you'd expect
   from its name. Anything unrecognized prints an error, dumps the help
   text, and exits `1`.

---

## 11. What v3 added (RedForge)

Everything below is in the current `redforge` file; function names are the
ones to search for.

### Identity of the tool
- `VERSION`, `APP_NAME` (display name — change this one line to rename the
  tool everywhere) and `APP_CMD` (derived from the actual file name, so every
  usage example follows `mv`/renames automatically).

### Environment detection (`detect_*`)
- `detect_distro` now also records `DISTRO_VERSION` and sets
  `DISTRO_SUPPORTED=true` for Kali or Parrot, matching on `ID` first and
  falling back to `ID_LIKE`/`PRETTY_NAME`. `distro_check_label` is the one-line ✔/✘ verdict.
- `detect_containers` fills `ENGINE_DOCKER` / `ENGINE_PODMAN` (installed,
  version, running/ready) and `IN_CONTAINER`. If `docker --version` mentions
  podman it sets `DOCKER_IS_SHIM=true` instead of reporting a second engine.
- `cmd_doctor` assembles status rows and renders them; `cmd_search` /
  `menu_search` do case-insensitive search over key + name + description.

### Rich UI layer
- A small Python/Rich program is embedded at the **end of the file** inside a
  no-op heredoc (`: <<'__REDFORGE_UI_PY__'`), so the tool stays one file and
  `bash -n` still passes. `ui_init` extracts it to
  `~/.cache/redforge/ui-<version>-<mtime>.py` and enables it only when stdout
  is a terminal, `NO_COLOR`/`--plain` aren't set, and `python3 -I -c 'import rich'` works.
- Bash does all logic and input; the renderer only draws. Data goes in as
  `key=value` arguments and `\x1f`-separated rows on stdin, so descriptions
  can contain `|` or `:`. Subcommands: `banner`, `dashboard`, `menu-main`,
  `menu-cat`, `tools`, `rows`, `summary`, `spin`.
- Every screen has a plain fallback: `banner`→`banner_plain`,
  `dashboard`→`dashboard_plain`, and the menus/doctor/list/search/summary
  keep their original `echo`/`printf` paths if the renderer exits non-zero.
- `spinner` shows a Rich spinner that polls the background step's PID via
  `/proc/<pid>/stat` (a zombie counts as finished), then bash prints the
  `✔ done (Ns)` / `✖ failed` line and the captured log on failure.

### Scan cache
- `scan_tool_counts` runs once (guarded by `SCAN_DIRTY`) and fills
  `TOOL_STATE[key]`; `recount_from_state` rebuilds category/grand totals
  instantly and `refresh_tool` re-checks a single tool after `install_tool`
  (now a wrapper around `_install_tool_impl`). System-level actions set
  `SCAN_DIRTY=1` to force one full rescan.

### New VM setup (`sys_fix_missing`, `sys_new_vm_setup`)
- Port of pimpmykali's `fix_all`, distro-aware via `is_kali`/`kali_only`/`skipn`.
  Helpers: `sys_kali_signingkey` (verifies the keyring by key fingerprint, not
  a pinned sha1), `sys_fix_grub` (appends to any existing cmdline; checks
  `/usr/sbin/update-grub` directly since `/usr/sbin` isn't in a normal PATH),
  `sys_fix_nmap_scripts`, `sys_install_chrome|ghidra|waybackrust|vscode`,
  `sys_fix_spike` (Kali only), `sys_apt_or_go`, and `sys_newvm_tools`
  (reuses existing installers listed in `NEWVM_TOOLS`).

### Container engines (`sys_install_container_engine`)
- Interactive choice of Podman / Docker / both, or `container <engine>`.
  Docker path handles the podman-docker shim conflict, enables the service
  and adds the user to `docker`; Podman path adds `uidmap` and
  `podman-compose`. `sys_fix_docker_compose` installs an engine if none exists.

### Impacket (`impacket_stable` + `impacket`)
- Distro package vs newest PyPI build in a pipx venv; `imp_ver_stable`,
  `imp_ver_latest`, `imp_ver_pypi`, `tool_version_suffix`/`tool_version_plain`,
  and `cmd_impacket`. Names don't collide (`impacket-*` vs `*.py`).

### Identity (`id_stage1_init`, `id_stage2_rename`, `id_stage3_cleanup`)
- Replaces pimpmypentest's `init` / `rename-user` / `cleanup`. Choices are
  kept in `/etc/redforge.conf` (falling back to a plan left in
  `/etc/pimpmypentest.conf`). The config is parsed as `KEY="value"` lines
  and validated, never sourced. `id_next_stage` picks the stage for the current
  user; rename refuses non-regular accounts (UID < 1000) and warns about
  auto-login and sudoers entries that still name the old user.
  `id_set_hostname` updates `/etc/hosts` before the live hostname.

### System fixes (`sys_fix_*`, `sys_check_vm`, `cmd_fix`)
- The non-catalogue items from the old tools menu: `sys_fix_timezone`,
  `sys_fix_keyboard`, `sys_fix_brokenxfce`, `sys_install_peas_opt`
  (GitHub releases API → `/opt/linpeas`, `/opt/winpeas`), `sys_fix_upgrade`
  ("pimpmyupgrade") and `sys_check_vm` — the full hypervisor step, including
  `_vbox_iso_install` (host-matched VirtualBox Guest Additions) and the
  `vboxsf` group. `sys_check_vm` replaces `install_vm_guest_tools` in the
  new-VM flow and in `vm-tools`. Dispatcher: `cmd_fix`, list in `cmd_fix_list`.

### Bare-metal support (`detect_hardware`, `sys_baremetal_setup`)
- **Detection.** `is_bare_metal` is true when `VIRT_TYPE` is empty.
  `REDFORGE_VIRT` overrides `systemd-detect-virt` (e.g. `none` to force bare
  metal, `vmware` to force a VM) and is mainly a test hook. `detect_hardware`
  runs once at dispatch, only on bare metal, and fills `HW_CHASSIS`
  (DMI chassis type, upgraded to `laptop` if a `BAT*` power supply exists, so
  ARM boards with no DMI still work), `HW_MODEL` (DMI vendor/product, falling
  back to the device-tree model), `HW_CPU_VENDOR`, `HW_GPUS` (PCI vendor IDs
  under `/sys/class/drm`), `HW_WIFI` (chipset vendor of each wireless
  interface), `HW_BOOT`/`HW_SB` (UEFI vs BIOS; Secure Boot read from efivars)
  and `HW_NVME`. All paths go through `_hw`, which prefixes `RF_SYSROOT`, so
  the logic can be tested against a fake `/sys` and `/proc` tree.
- **Setup flow.** `sys_baremetal_setup` (CLI: `hardware`, `fix hardware`; menu
  `G`) installs, without asking: CPU microcode, generic firmware, firmware for
  the detected Wi-Fi and AMD GPU, `smartmontools`, `fwupd`, and `nvme-cli` if an
  NVMe drive exists. Everything with a trade-off goes through `_ask_yn`:
  NVIDIA driver + CUDA, AMD/Intel/CPU OpenCL for hashcat, TLP (laptops only),
  monitor-mode Wi-Fi drivers, and Timeshift. `_ask_yn` returns the default
  (no) when stdin isn't a terminal, and under `--dry-run` only prints the
  question. `_sb_note` warns about MOK enrollment when Secure Boot is on.
- **Dispatch.** `sys_platform_setup` picks `sys_baremetal_setup` or
  `sys_check_vm`; it backs `vm-tools`, menu `G` and the platform step of
  `sys_fix_missing`. `NEWSYS_LABEL`/`GUEST_LABEL` change the menu text, and the
  Rich renderer receives them as `new_label=`/`guest_label=`.
- **Safety gates.** On bare metal `sys_fix_grub` (`mitigations=off`) and
  `install_disable_power_mgmt` (sleep, lid action, screen lock) ask first and
  default to no; identity stage 1 warns that no VM snapshot exists. VM
  behaviour is unchanged.
- **doctor.** Shows Platform, a Hardware row, and a Secure Boot warning.
  `virt_label` reads "Bare Metal (laptop)" etc.

### Zsh block markers
- Managed `~/.zshrc` blocks are now wrapped in `# redforge-<name>-start/end`.
  `replace_block` also deletes any `# pimpmypentest-<name>-start/end` block
  first, so upgrading migrates instead of duplicating; `is_shell_configured`
  and `migrate_legacy_block` recognise both generations.

### Flags and dispatch
- Pre-scanned early (colors are set up before the main loop): `--no-color`,
  `--plain`, `--no-anim`. `--dry-run` is stripped as before. New routes:
  `version`, `doctor`/`status`, `search`, `impacket [repair]`, `container`, `identity`, `fix`, `hardware`.
  Unknown commands get a did-you-mean suggestion (`suggest_command`).
