# RedForge — full code walkthrough

Personal reference notes: the complete source of `~/Desktop/RedForge/redforge`,
broken into sections in file order, each block of real code followed by a
plain-English explanation of what it does and why. Pairs with `README.md`
(usage-focused) — this file is the "read the code" version.

> **Note:** sections 1–10 quote the original v1 source, with command examples
> updated to `./redforge`. The structure,
> function names and flow still apply, but the file has grown (v3 is ~5,600
> lines) and the tool catalog was later trimmed. **Section 11** covers what v3
> added, **section 12** is the current catalog (generated from the script),
> **section 13** is uninstall, **section 14** covers unattended runs, logging and sudo handling,
> **section 15** the pinned and checksum-verified downloads, **section 16** the CI, and
> **section 17** bare metal and CPU architecture.

## Table of contents

1. [Header & configuration](#1-header--configuration)
2. [Distro & virtualization detection](#2-distro--virtualization-detection)
3. [Banner](#3-banner)
4. [Execution helpers — spinner, run_step, dry_or_run, ensure_dir](#4-execution-helpers)
5. [Dependency helpers — check_tool, check_pkg](#5-dependency-helpers)
6. [Install-state checking system](#6-install-state-checking-system)
7. [Tool definitions — the four install patterns](#7-tool-definitions--the-four-install-patterns)
8. [Tool install functions, by category](#8-tool-install-functions-by-category)
9. [Shell setup — zsh, prompt styles, color themes, extras](#9-shell-setup--zsh-prompt-styles-color-themes-extras)
10. [Menu / dispatch](#10-menu--dispatch)
11. [What v3 added (RedForge)](#11-what-v3-added-redforge)
12. [The current catalog](#12-the-current-catalog-122-tools-14-categories)
13. [Uninstall](#13-uninstall)
14. [Unattended runs, logging and sudo handling](#14-unattended-runs-logging-and-sudo-handling)
15. [Pinned and verified downloads](#15-pinned-and-verified-downloads)
16. [CI](#16-ci)
17. [Bare metal and CPU architecture](#17-bare-metal-and-cpu-architecture)
18. [What v3.2 added — output, paths, shell PATH block, toolchains, system upgrade](#18-what-v32-added)
19. [What v3.3 and v3.4 added — prompt styles, themes, extras, RedForge look, end-to-end container tests](#19-what-v33-and-v34-added)

---

## 1. Header & configuration

```bash
#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────
# redforge — interactive red team tool installer for Kali/Parrot
#
# Usage: ./redforge [--dry-run]
#        ./redforge list
#        ./redforge install <category> [tool]
#        ./redforge install-all
#        ./redforge shell
#
# The `shell` command writes managed ~/.zshrc blocks (marked
# `# redforge-<name>-start` … `-end`), so it is safe to re-run.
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
  [osint]="theharvester amass sherlock maigret ghunt metagoofil holehe shodan_cli bbot subfinder"
  [webapp]="ffuf sqlmap nuclei httpx katana feroxbuster wfuzz testssl arjun jwt_tool xsstrike webanalyze sslyze"
  [phishing]="gophish"
  [ad]="impacket_stable impacket bloodhound bloodhound_ctl bloodhound_cli bloodhound_py bloodbash bloodyad certipy_ad asrepcatcher ldapdomaindump adidnsdump group3r adrecon adpathfinder netexec sccmsecrets pre2k invoke_pre2kspray bofhound adexplorersnapshot pkinit_tools pywhisker targeted_kerberoast timeroast inveigh domain_password_spray coercer kerbrute enum4linux_ng sharphound rusthound soaphound soapy adwsdomaindump rubeus smbmap trevorspray pypykatz lsassy donpapi hekatomb pyldapsearch petitpotam krbrelayx plumhound pingcastle sharpldapmonitor sccmhound sift certify stifle add_altsecidmapping whisker sharpsccm cmloot dsinternals adcstemplate"
  [privesc]="peass_ng pspy linux_exploit_suggester seatbelt privesccheck set_userrights"
  [c2]="penelope sliver rlwrap php_reverse_shell chisel donut evilginx pypsrp hydra"
  [pivot]="ligolo_ng rdp2tcp remmina xfreerdp3"
  [recon]="naabu masscan gobuster dirsearch smb_killer udpz rustscan nessus"
  [web]="updog"
  [winpostex]="mimikatz lazagne sysinternals"
  [cloud]="aws_cli pacu"
  [opsec]="proxychains_ng"
  [system]="sublime_text terminator system_update"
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

> This is the v1 snapshot: tools dropped from the catalog have been removed
> from the listings below, `masscan` was added, but tools added after v1 are
> not quoted here. See **section 12** for the full current list.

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
  # NetExec is not on PyPI ('pipx install netexec' finds nothing) — install the pinned GitHub commit
  dry_or_run "Installing NetExec via pipx" pipx install "$(rf_git_spec https://github.com/Pennyw0rth/NetExec)"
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

TOOL_NAME[coercer]="Coercer"
TOOL_DESC[coercer]="Automates authentication-coercion attacks (PetitPotam-style) against a list of targets to force them to auth to you."
TOOL_CHECK[coercer]="pipx:coercer"
install_coercer() {
  is_installed_pipx coercer && { skip "Coercer"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Coercer via pipx" pipx install coercer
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
- **`install_kerbrute`/`install_subfinder`/`install_webanalyze`** use `go install` (not apt/pipx) because they are Go
  tools with no Debian package; the binary lands in `~/go/bin`, which isn't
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

TOOL_NAME[masscan]="masscan"
TOOL_DESC[masscan]="Internet-scale async TCP port scanner — scans whole ranges in minutes (needs root/raw sockets; keep --rate sane on a client network)."
TOOL_CHECK[masscan]="apt:masscan cmd:masscan"
install_masscan() {
  if is_installed_apt masscan || is_installed_cmd masscan; then skip "masscan"; return 0; fi
  apt_install masscan "https://github.com/robertdavidgraham/masscan (build from source: make)"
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
  is_installed_pipx pacu && { skip "Pacu"; return 0; }
  check_tool pipx pipx
  # upstream dropped install.sh; Pacu is published on PyPI
  dry_or_run "Installing Pacu via pipx" pipx install pacu
  info "Requires the AWS CLI tool's credentials (or its own 'set_keys') — launch with: pacu"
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
  tweaks, scoped down to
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
  # GHunt pins pillow 10.x, which has no wheel for new Pythons and compiles from source
  tc_apt_need build-essential python3-dev libjpeg-dev zlib1g-dev
  dry_or_run "Installing GHunt via pipx" pipx install ghunt
  info "Run 'ghunt login' once to authenticate before using its lookup commands."
}

TOOL_NAME[metagoofil]="Metagoofil"
TOOL_DESC[metagoofil]="Harvests public documents (pdf/doc/xls/etc.) from a domain and extracts metadata (authors, software, paths)."
TOOL_CHECK[metagoofil]="apt:metagoofil"
install_metagoofil() {
  is_installed_apt metagoofil && { skip "Metagoofil"; return 0; }
  dry_or_run "Installing metagoofil" sudo apt-get install -y -qq metagoofil
}

TOOL_NAME[holehe]="Holehe"
TOOL_DESC[holehe]="Checks an email address against 120+ sites' password-reset/signup flows to find where it's registered."
TOOL_CHECK[holehe]="pipx:holehe"
install_holehe() {
  is_installed_pipx holehe && { skip "Holehe"; return 0; }
  check_tool pipx pipx
  dry_or_run "Installing Holehe via pipx" pipx install holehe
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

TOOL_NAME[wfuzz]="wfuzz"
TOOL_DESC[wfuzz]="Veteran web fuzzer — payload injection into any part of a request (URL, headers, POST body, cookies)."
TOOL_CHECK[wfuzz]="apt:wfuzz"
install_wfuzz() {
  is_installed_apt wfuzz && { skip "wfuzz"; return 0; }
  dry_or_run "Installing wfuzz" sudo apt-get install -y -qq wfuzz
}

TOOL_NAME[testssl]="testssl.sh"
TOOL_DESC[testssl]="TLS/SSL configuration scanner — protocol/cipher weaknesses, cert issues, known vulns (Heartbleed, etc.)."
TOOL_CHECK[testssl]="apt:testssl.sh"
install_testssl() {
  is_installed_apt testssl.sh && { skip "testssl.sh"; return 0; }
  dry_or_run "Installing testssl.sh" sudo apt-get install -y -qq testssl.sh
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

## 9. Shell setup — zsh, prompt styles, color themes, extras

`./redforge shell` (menu: *Shell — prompt style, colors, extras*) always
installs and wires **zsh, zsh-autosuggestions, zsh-syntax-highlighting, fzf**
and a **history block** (50k entries, shared, deduped, history-first
suggestions). On top of that the user picks a prompt style, a color theme and
extras. v3.3 replaced the single hard-coded Exegol prompt with this picker;
the old look is the `classic` style in the `kali-red` theme, which is the default.

### Settings

| Setting | Values | Where |
|---|---|---|
| `PROMPT_STYLES` | `classic exegol hud minimal powerline report starship` | labels/descriptions in `PROMPT_STYLE_LABEL` / `PROMPT_STYLE_DESC` |
| `PROMPT_PARTS` | `client target vpn git venv took exit clock` | defaults per style in `PROMPT_SHOW_DEFAULT`; `SHOW=` in `shell.conf` only when they differ, `none` = nothing |
| `PROMPT_THEMES` | `kali-red matrix red-team blue-team purple-team cyberpunk blood ghost dracula tokyo-night` | `PROMPT_THEME_COLORS[theme]` = 10 colors: frame user host path accent skull error, then for Powerline/Starship segment-1 bg, segment-1 text, segment-2 bg (zsh names or 256-color numbers) |
| `STARSHIP_PRESETS` | `redforge tokyo-night gruvbox-rainbow pastel-powerline catppuccin-powerline bracketed-segments plain-text-symbols no-nerd-font` | `redforge` = `starship_theme_toml <theme>` (generated from the RedForge theme); the rest come from `starship preset <name>` on stdout. (`-o <file>` refuses an existing file, which broke previews and re-applying in 3.3.0.) |
| `SHELL_EXTRAS` | `helpers zoxide eza atuin engage safehist compact toolcolors` | code in `shell_extras_code`, apt packages in `SHELL_EXTRA_PKGS`; `shell_drop_missing_extras` turns off zoxide/eza/atuin when the tool isn't there after the install step |

The choice is stored in `~/.config/redforge/shell.conf` (`STYLE=`, `THEME=`,
`STARSHIP=`, `EXTRAS=`). `shell_conf_load` parses it as plain `KEY="value"`
lines — never `source`d — and ignores any value that isn't in the lists above.

### How a prompt is built and previewed

- `prompt_code <style> <theme>` prints the zsh code for one style: a shared
  prelude (`promptinit; prompt off` — see the Parrot bug below —
  `PROMPT_SUBST`, `VIRTUAL_ENV_DISABLE_PROMPT=1`, the seven `RF_*` color
  variables, `rf_venv`, `rf_tunip`, `rf_vpn`) and then the style's own `PROMPT` /
  `RPROMPT`. Colors are variables, so one style serves every theme.
- `rf_tunip` reads the first IPv4 of a `tun*`/`wg*` interface with `ip -4 -o
  addr`; the HUD shows it only when a VPN is up, and `$TARGET` only when set
  (`settarget 10.10.10.5`).
- `prompt_render <style> <theme> idle|busy` runs that code in `zsh -f` and
  expands it with `print -P`, so previews are drawn by zsh itself with the real
  username, hostname and colors. `busy` fakes a venv, a VPN IP, a target, the
  `/usr/share` directory and exit code 1. Results are cached in `_RF_PREVIEW`;
  `prompt_warm` fills the cache before a picker opens, because the picker
  header runs in a subshell. Starship previews run `starship prompt` against a
  temporary config made from the preset.
- The pickers (`shell_pick_style`, `shell_pick_theme` / `shell_pick_starship`,
  `shell_pick_extras`) are ordinary `ui_run` lists with
  `UI_HDRFN=ui_header_prompt_preview`, which re-renders the preview for the
  highlighted row on every key press. `shell_picker` walks them; Esc steps back.
- `./redforge shell styles` (`cmd_shell_styles`) prints every style in the
  current theme and every theme in the classic style, without changing anything.

### What gets written

`shell_apply_prompt`:

1. `shell_strip_legacy` deletes every managed block, current or old:
   markers from older versions of the script and `redforge-*` for
   `exegol-prompt`, `prompt`, `history-tuning` and `extras`. This is what
   stops a machine set up by an older version of the script from ending up
   with two prompts.
2. Appends `# redforge-history-tuning-start…end`,
   `# redforge-prompt-start…end` and, if any extras are ticked,
   `# redforge-extras-start…end`.
3. For Starship, backs up `~/.config/starship.toml` and writes the preset.
4. Saves `shell.conf`, then runs `zsh -n ~/.zshrc`; if the file doesn't parse,
   the newest `~/.zshrc.bak.*` is put back.

Before that, `cmd_shell` backs up `~/.zshrc`, runs `preflight_shell` (zsh, fzf,
the two plugins) and `shell_need_packages` (apt packages for the ticked
extras, plus `starship`). `tc_apt_need` treats a package as present if its
command already exists (`nc` from netcat-traditional, `batcat`, …), so sudo is
only asked for when something is really missing. If Starship isn't in the
distro's repos, the style falls back to `classic` with a warning.

Non-interactive use: `./redforge shell --style hud --theme nord --extras
helpers,zoxide` (or `--preset <starship-preset>`, `--extras none`) skips the
picker and the confirmation. Unknown values are rejected with the valid list.

### The Parrot prompt-theme bug and its fix

**Symptom observed on this machine:** the managed prompt block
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

**The fix**, at the top of every prompt block (the shared prelude in `prompt_code`):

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
# Current output of `./redforge --help`:
USAGE   ./redforge [command] [options]

GET STARTED
  (no command) / menu         Interactive menu — just run it
  doctor                      Check distro (Kali/Parrot), Docker/Podman, key dependencies
  version                     Print the version
  list                        List all categories and tools with install status
  search <term>               Find a tool by name or description
  outdated [--all] [target]   Check installed tools against apt / PyPI / git pins / Go (read-only); target = category or tool
  update [target…]            Update outdated tools (apt, pipx, git clones, Go) after showing the plan; --no-refresh skips apt update; --latest ignores pins
  state [list|sync|path|reset]  Show the install state file (~/.config/redforge/installed.tsv)
  impacket [repair]           Show installed Impacket versions (stable + latest) and newest on PyPI; repair reinstalls the distro build

KEEP CURRENT
  upgrade [--check]           Upgrade Kali/Parrot: preflight → apt update → plan (removals, kernel, Python) → ask →
                              full-upgrade → autoremove/autoclean → headers → pipx repair → reboot check
                              --check previews only · --no-refresh skips apt update · --yes for unattended runs

DEV TOOLCHAINS
  toolchain [status]          pipx, Go, Rust and Nim: versions, health, shell PATH
  toolchain all               Set up all of them (Rust with the Windows target, Nim with both package sets)
  toolchain pipx [setup|upgrade|repair|install <app>]
  toolchain rust [setup|windows|update|verify]
  toolchain nim  [setup|windows|linux|add <pkg>|update|verify]
  toolchain shell             Put pipx, Go, Rust and Nim on PATH in ~/.zshrc and ~/.bashrc (one managed block)

INSTALL
  install <category>          Install every tool in a category
  install <category> <tool>   Install a single tool
  install-all                 Install everything
  pins [list|check|update]    Show / verify / refresh the pinned download checksums (redforge.pins)
  uninstall <tool>            Remove an installed tool (apt/pipx/git clone/binaries) — asks first; --yes skips the prompt

SHELL
  shell                       Pick a prompt style + color theme with a live preview, plus extras
                              (zsh, autosuggestions, syntax highlighting, fzf and history always)
  shell styles                Show every prompt style and color theme, rendered
  shell --style S --theme T --extras a,b
                              Same without the picker. Styles: classic exegol hud minimal powerline report starship
                              Themes: kali-red dracula catppuccin tokyo-night nord gruvbox matrix mono
                              Starship: --preset tokyo-night|gruvbox-rainbow|pastel-powerline|...
                              Extras: helpers zoxide eza atuin engage safehist compact toolcolors (or none)
  shell restore               Roll ~/.zshrc back to a backup taken before 'shell'

SYSTEM & VM SETUP
  newvm                       First-run: fix-missing + personal toolset + guest tools (+ optional root login)
  fix-missing                 Full-parity fixes (headers, tools, rockyou, go/pipx, grub, sources, smb, binfmt)
  my-toolset                  Install your personal toolset (also offered inside newvm)
  my-toolset list             Show your toolset's tools + install status, without installing anything
  my-toolset edit             Pick your toolset with arrow keys + space (saved to ~/.config/redforge/toolset.conf)
  my-toolset add|remove <t>   Add or remove tools without the picker
  my-toolset extras           Install your toolset first, then pick extra tools for this engagement
  my-toolset reset            Go back to the built-in default toolset
  maintenance [sub]           update | upgrade | autoremove | fixbroken | all (default: all)
  fix <item>                  signkey | timezone | keyboard | upgrade | headers | vm | hardware | brokenxfce | peas | vscode | grub
  vm-tools                    Platform setup: guest additions on a VM, drivers/firmware on bare metal
  hardware                    Bare-metal hardware setup (microcode, firmware, GPU/Wi-Fi drivers, laptop)
  identity [stage]            New sudo user instead of kali/parrot + custom hostname (init | rename | cleanup | username | hostname | status)
  container [docker|podman|both]  Install a container engine (Docker and/or Podman) + compose
  mirror                      Fastest-Kali-mirror speedtest, then rewrite sources.list (on confirm)
  enable-root                 Opt-in, gated root-login enable (interactive only)

OPTIONS
  --dry-run                   Show what would run; change nothing
  --yes, -y, --auto           No questions: take the default (newvm runs fully unattended — installs your
                              toolset, never enables root login). Needs passwordless sudo, or a cached password.
  --latest                    Ignore pins; fetch upstream latest (checked against GitHub's release digest when it has one)
  --strict                    Refuse any download that has no pin/checksum to verify it
  --allow-unverified          Allow running an unpinned vendor install script (still shows you its sha256)
  --plain                     Numbered menus instead of arrow-key menus (automatic without a TTY)
  --no-color                  No colors (also honours NO_COLOR; automatic when piped)
  -V, --version               Print the version
  -h, --help                  This help

MENU SHORTCUTS
  Arrow keys + Enter · space ticks tools · /term search · Esc back/quit  (--plain = numbered menus with letters)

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
    echo -e "  ${YELLOW}S)${NC} Shell — prompt style, colors, extras"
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

### Output (pure bash)
- The script has no Python dependency. An earlier version embedded a Rich
  renderer and later a Textual TUI at the end of the file; both were removed.
  Everything is plain `echo`/`printf` with ANSI colors, which switch off
  automatically when output isn't a terminal, when `NO_COLOR` is set, or with
  `--no-color`. `--plain` and `--no-anim` are still accepted and ignored.
- `banner`→`banner_plain` and `dashboard`→`dashboard_plain` draw the header;
  the menus, doctor, list, search and summary are plain text.
- `spinner` shows a Braille spinner while a background step runs, polling its
  PID, then prints the done/failed line and the captured log on failure.

### Scan cache
- `scan_tool_counts` runs once (guarded by `SCAN_DIRTY`) and fills
  `TOOL_STATE[key]`; `recount_from_state` rebuilds category/grand totals
  instantly and `refresh_tool` re-checks a single tool after `install_tool`
  (now a wrapper around `_install_tool_impl`). System-level actions set
  `SCAN_DIRTY=1` to force one full rescan.

### New VM setup (`sys_fix_missing`, `sys_new_vm_setup`)
- The fix-all bundle, distro-aware via `is_kali`/`kali_only`/`skipn`.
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
- Three stages: `init`, `rename-user`, `cleanup`. Choices are
  kept in `/etc/redforge.conf`. The config is parsed as `KEY="value"` lines
  and validated, never sourced. `id_next_stage` picks the stage for the current
  user; rename refuses non-regular accounts (UID < 1000) and warns about
  auto-login and sudoers entries that still name the old user.
  `id_set_hostname` updates `/etc/hosts` before the live hostname.

### System fixes (`sys_fix_*`, `sys_check_vm`, `cmd_fix`)
- The non-catalogue items from the old tools menu: `sys_fix_timezone`,
  `sys_fix_keyboard`, `sys_fix_brokenxfce`, `sys_install_peas_opt`
  (GitHub releases API → `/opt/linpeas`, `/opt/winpeas`), `sys_fix_upgrade`
  and `sys_check_vm` — the full hypervisor step, including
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
  menu text is built from them.
- **Safety gates.** On bare metal `sys_fix_grub` (`mitigations=off`) and
  `install_disable_power_mgmt` (sleep, lid action, screen lock) ask first and
  default to no; identity stage 1 warns that no VM snapshot exists. VM
  behaviour is unchanged.
- **doctor.** Shows Platform, a Hardware row, and a Secure Boot warning.
  `virt_label` reads "Bare Metal (laptop)" etc.

### Zsh block markers
- Managed `~/.zshrc` blocks are wrapped in `# redforge-<name>-start/end`.
  `replace_block` deletes any existing copy of the block first, so re-running
  refreshes it instead of duplicating; `is_shell_configured` checks the marker.

### Flags and dispatch
- Pre-scanned early (colors are set up before the main loop): `--no-color`,
  `--dry-run` is stripped as before. New routes:
  `version`, `doctor`/`status`, `search`, `impacket [repair]`, `container`, `identity`, `fix`, `hardware`.
  Unknown commands get a did-you-mean suggestion (`suggest_command`).

---

## 12. The current catalog (122 tools, 14 categories)

Section 8 quotes the original v1 source, so it only covers the tools that
existed then. This section is generated from the current script and is the
accurate list. `./redforge list` is the live version with install status.

**How the catalog was trimmed.** Tools that Kali and Parrot already ship by
default were dropped from the catalog (checked against the `kali-linux-default`
metapackage and Parrot's `parrot-tools-full`), plus a set of stale or niche
tools. A default tool is kept only if `newvm` or `MY_TOOLSET` installs it, so
a fresh minimal install still gets it. The Password Cracking category went
away because Hashcat and John were its only members.

- Dropped as already-default: Nmap, Metasploit, Burp Suite Community, Hashcat,
  John, Nikto, WPScan, WhatWeb, Commix, Responder, Evil-WinRM, nbtscan,
  SpiderFoot, Recon-ng, dnsrecon, ExifTool, wafw00f, joomscan.
- Dropped as stale/niche: clair-scanner, nfsshell, ikeforce, dnscan, WhatWaf,
  webtech, JuicyPotatoNG, the ZeroLogon and PrintNightmare PoCs, AutoBlue,
  Sticky-Keys-Slayer, ADScan Pro, Mangle, RedWarden, Kali-Undercover.
- Added since v1 (examples): masscan, Remmina, xfreerdp3 (FreeRDP 3),
  BloodHound CE helpers, and the AD tooling in the `ad` table below.

**Tags.** `N` = installed by `newvm` (the `NEWVM_TOOLS` list), `M` = in your
personal `MY_TOOLSET`. **Method** is read from the tool's `install_<key>`
function: apt, pipx, go install, git clone, download (binary/script), or custom.

### OSINT (`osint`) — 13

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| theHarvester | `theharvester` | apt | N | Email/subdomain/employee-name recon aggregator across search engines and public APIs. |
| Amass | `amass` | apt | N | OWASP subdomain enumeration and external attack-surface mapping. |
| Sherlock | `sherlock` | pipx |  | Username enumeration across hundreds of social platforms. |
| Maigret | `maigret` | pipx |  | Deeper username OSINT than Sherlock — 200+ sites plus profile-detail parsing/report generation. |
| GHunt | `ghunt` | pipx |  | Google account OSINT — Gaia ID resolution, Calendar, Maps reviews, and other exposed Google account artifacts. |
| Metagoofil | `metagoofil` | apt |  | Harvests public documents (pdf/doc/xls/etc.) from a domain and extracts metadata (authors, software, paths). |
| Holehe | `holehe` | pipx |  | Checks an email address against 120+ sites' password-reset/signup flows to find where it's registered. |
| Shodan CLI | `shodan_cli` | pipx |  | Command-line client for Shodan's internet-wide device/service search — quick exposure checks by IP/org/query. |
| bbot | `bbot` | pipx |  | Recursive OSINT / attack-surface scanner (subdomains, ports, web, cloud buckets) from BlackLantern — modular, chainable recon. |
| subfinder | `subfinder` | go install |  | Fast passive subdomain enumeration from ProjectDiscovery — pulls from dozens of sources, chains into httpx/nuclei. |

### Web App Pentesting (`webapp`) — 14

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| ffuf | `ffuf` | apt | N | Fast Go-based fuzzer — directories, parameters, headers, vhosts, not just paths. |
| sqlmap | `sqlmap` | apt | N | SQL injection detection and exploitation automation. |
| Nuclei | `nuclei` | apt | M | Template-driven vulnerability scanner (ProjectDiscovery) with a huge community template library. |
| httpx (ProjectDiscovery) | `httpx` | apt | M | Fast HTTP probing (ProjectDiscovery) — tech detection, status/title/screenshot, chains into nuclei/katana. |
| katana | `katana` | apt | M | Fast, headless-capable web crawler (ProjectDiscovery) — feeds URLs into httpx/nuclei pipelines. |
| feroxbuster | `feroxbuster` | apt | M | Recursive content discovery, faster than dirsearch on large directory trees. |
| wfuzz | `wfuzz` | apt | N | Veteran web fuzzer — payload injection into any part of a request (URL, headers, POST body, cookies). |
| testssl.sh | `testssl` | apt |  | TLS/SSL configuration scanner — protocol/cipher weaknesses, cert issues, known vulns (Heartbleed, etc.). |
| Arjun | `arjun` | pipx |  | HTTP parameter discovery — finds hidden GET/POST/JSON parameters an app accepts but doesn't document. |
| jwt_tool | `jwt_tool` | git clone |  | JWT security testing — signature tampering, alg-confusion, known-key/weak-secret cracking, claim fuzzing. |
| XSStrike | `xsstrike` | git clone |  | Advanced XSS detection — context-aware payload generation, DOM analysis, WAF fingerprinting/bypass. |
| webanalyze | `webanalyze` | go install |  | Wappalyzer fingerprinting at scale (Go) — crawl and tech-ID many hosts quickly. |
| SSLyze | `sslyze` | pipx |  | Scriptable TLS/SSL configuration scanner (ciphers, protocols, cert chain, known TLS flaws). |

### Phishing (`phishing`) — 1

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| GoPhish | `gophish` | download |  | Open-source phishing campaign framework — templates, landing pages, tracking, and result dashboards. |

### Active Directory Tools (`ad`) — 73

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| Impacket (stable) | `impacket_stable` | apt | N | Distro-packaged Impacket — the build most tools work with. Commands: impacket-secretsdump, impacket-GetUserSPNs, … |
| Impacket (latest) | `impacket` | pipx | N | Newest Impacket from PyPI in an isolated pipx venv. Commands: secretsdump.py, GetUserSPNs.py, … Can break some tools — use alongside stable. |
| BloodHound (GUI/CE) | `bloodhound` | apt / docker-compose fallback | M | Graph-based AD/Azure attack path analysis tool — self-hosted Community Edition web UI. |
| BloodHound Control Scripts | `bloodhound_ctl` | download | M | bloodhound-stop/-restart/-status wrappers in ~/.local/bin — the apt 'bloodhound' package ships only start + first-run setup, no stop/status of its own. |
| BloodHound CLI | `bloodhound_cli` | download |  | Official CLI for managing a self-hosted BloodHound Community Edition deployment. |
| BloodHound.py (CE Ingestor) | `bloodhound_py` | pipx |  | Python ingestor that collects AD data for BloodHound CE — adds 'bloodhound-ce-python' to PATH. |
| BloodBash | `bloodbash` | pipx | M | Serverless BloodHound alternative — ingests the same collector output BloodHound does for quick AD enumeration, with no database or web UI to stand up. |
| BloodyAD | `bloodyad` | pipx | M | AD privilege escalation framework for DACL abuse (ACL-based attacks like write permissions on objects). |
| Certipy | `certipy_ad` | pipx |  | AD CS (Active Directory Certificate Services) enumeration and abuse tool — finds and exploits ESC1-style misconfigurations. |
| ASRepCatcher | `asrepcatcher` | pipx |  | Listens for and captures AS-REP hashes on the fly by manipulating DNS/timing during password-spray-style AS-REQs. |
| ldapdomaindump | `ldapdomaindump` | pipx |  | Dumps an AD domain via LDAP into human-readable HTML/JSON/greppable reports (users, groups, computers, policy). |
| adidnsdump | `adidnsdump` | pipx | M | Dumps AD-integrated DNS zones over LDAP — finds internal hostnames DNS recon alone would miss. |
| Group3r | `group3r` | download |  | Enumerates AD Group Policy Objects (GPOs) and flags misconfigurations — run from a domain-joined Windows host. |
| ADRecon | `adrecon` | git clone |  | One-pass PowerShell extraction of ACLs, GPOs, trusts, and CA templates into a single Excel report — run on a domain host. |
| AD-PathFinder | `adpathfinder` | git clone |  | Attack-path mapping across AD, ADCS, SCCM, and MSSQL on top of BloodHound CE + OpenGraph data — finds the choke points that collapse the most attack paths at once. |
| NetExec | `netexec` | pipx | N | Swiss-army-knife network protocol pentesting tool (SMB/WinRM/LDAP/SSH/etc.) — spiritual successor to CrackMapExec. |
| SCCMSecrets.py | `sccmsecrets` | git clone |  | Exploits misconfigured SCCM (Configuration Manager) Policies/Network Access Accounts to extract credentials. |
| Pre2k | `pre2k` | pipx / git clone | M | Finds and exploits pre-Windows 2000 compatible computer accounts with predictable default passwords. |
| Invoke-Pre2kSpray | `invoke_pre2kspray` | download |  | Low-noise pre2k-style password spray (PowerShell) that skips actively-rotating (recently password-changed) computer accounts. |
| bofhound | `bofhound` | pipx | M | Parses Beacon Object File (BOF) output from Cobalt Strike/Sliver AD collection into BloodHound-importable JSON — OPSEC-friendly ingestion. |
| ADExplorerSnapshot.py | `adexplorersnapshot` | pipx |  | Converts a Microsoft-signed AD Explorer snapshot into BloodHound JSON — collect with a legitimate tool, avoid offensive-collector signatures. |
| PKINITtools | `pkinit_tools` | download | M | gettgtpkinit / getnthash / gets4uticket — Kerberos PKINIT abuse scripts (certificate-based auth attacks). |
| pywhisker | `pywhisker` | download | M | Abuses msDS-KeyCredentialLink for Shadow Credentials attacks (adds attacker-controlled certs to an account). |
| targetedKerberoast | `targeted_kerberoast` | download | M | Kerberoasts accounts without needing an SPN-granting privilege — requests service tickets for accounts you specify. |
| Timeroast | `timeroast` | git clone |  | Retrieves unauthenticated MS-SNTP hashes for every machine account via NTP, for offline cracking — no domain creds needed. |
| Inveigh | `inveigh` | git clone | M | Windows-side LLMNR/NBNS/mDNS spoofer and man-in-the-middle tool (C#/PowerShell, run on a Windows host/relay point). |
| DomainPasswordSpray | `domain_password_spray` | download | M | PowerShell script for password-spraying an AD domain (respects lockout policy). |
| Coercer | `coercer` | pipx |  | Automates authentication-coercion attacks (PetitPotam-style) against a list of targets to force them to auth to you. |
| Kerbrute | `kerbrute` | go install |  | Fast Kerberos pre-auth username enumeration and password spraying — no lockout-triggering LDAP/SMB binds. |
| enum4linux-ng | `enum4linux_ng` | apt | N | Modernized SMB/AD enumeration (users, groups, shares, policy) — actively maintained successor to enum4linux. |
| SharpHound | `sharphound` | download |  | Official native Windows BloodHound collector — an OPSEC-tunable alternative to the Python ingestor for on-host collection. |
| RustHound-CE | `rusthound` | download | M | Cross-platform (Rust) BloodHound Community Edition collector — runs from a Linux attack box, no Windows foothold needed. |
| SOAPHound | `soaphound` | git clone |  | Collects AD data via Active Directory Web Services (ADWS) instead of direct LDAP — a quieter network footprint. C#, run on Windows. |
| SOAPy | `soapy` | pipx | M | Offensive Active Directory Web Services (ADWS) interaction over a SOCKS5 proxy — enumerate/act through ADWS from a pivot instead of direct LDAP. |
| adwsdomaindump | `adwsdomaindump` | pipx / git clone | M | Dumps Active Directory information via ADWS (SOAP) rather than LDAP, for a quieter, more evasion-friendly collection footprint. |
| Rubeus | `rubeus` | git clone | M | Kerberos ticket abuse toolkit (ticket requests/renewal, kerberoasting, ASREPRoasting, ticket harvesting) — .NET, standard Impacket companion. |
| smbmap | `smbmap` | pipx |  | Enumerates SMB share access/permissions across hosts, and can read/write/exec over shares with creds. |
| TREVORspray | `trevorspray` | pipx | M | Modular password sprayer (O365/external) with SSH-proxy IP rotation and lockout/MFA awareness. |
| pypykatz | `pypykatz` | pipx |  | Pure-Python Mimikatz — parses LSASS minidumps, SAM/SECURITY/SYSTEM hives, and DPAPI offline (no binary on target). |
| lsassy | `lsassy` | pipx |  | Remotely dumps and parses LSASS across many hosts (also a NetExec module) to harvest credentials at scale. |
| DonPAPI | `donpapi` | pipx |  | Mass DPAPI secret harvesting across hosts (browser creds, saved RDP/WiFi, vaults) — needs local admin on targets. |
| HEKATOMB | `hekatomb` | pipx |  | Domain-wide DPAPI harvesting — pulls every machine/user DPAPI blob via the domain backup key and decrypts offline. |
| pyldapsearch | `pyldapsearch` | pipx |  | Runs ad-hoc LDAP queries and logs them in a format BOFHound can convert to BloodHound JSON — the Linux companion to bofhound. |
| PetitPotam | `petitpotam` | git clone |  | MS-EFSR authentication coercion (classic PetitPotam) — forces a DC/host to authenticate to you for relaying. |
| krbrelayx | `krbrelayx` | git clone |  | Kerberos relay / unconstrained-delegation TGT capture, plus addspn.py / dnstool.py / printerbug.py / dementor.py helpers. |
| PlumHound | `plumhound` | git clone | N | Turns a live BloodHound/Neo4j graph into HTML/CSV reports via canned queries — needs BloodHound + Neo4j running first. |
| PingCastle | `pingcastle` | download |  | AD security maturity/health audit with a scored HTML report (Windows, run against the domain). |
| SharpLDAPMonitor | `sharpldapmonitor` | git clone |  | Real-time monitoring of LDAP object/attribute changes in a domain (C#, plus Python/PowerShell versions in the repo). |
| SCCMHound | `sccmhound` | git clone |  | Collects SCCM/MCM data (local-admin and session info) into BloodHound — uses a SharpHoundCommon submodule, so clone --recursive. |
| Sift | `sift` | git clone |  | Hunts secrets/sensitive data across filesystems, SMB, AD, and M365 (cross-platform Go CLI). |
| Certify | `certify` | git clone | M | GhostPack ADCS enumeration/abuse (find vulnerable templates, request/forge certs) — Windows (.NET). |
| Stifle | `stifle` | git clone |  | Writes explicit certificate mappings to altSecurityIdentities (ESC14 abuse) — Windows (.NET). |
| Add-AltSecIDMapping.ps1 | `add_altsecidmapping` | git clone |  | SpecterOps ESC14 toolkit — writes an explicit X509 cert mapping to a victim's altSecurityIdentities attribute. |
| Whisker | `whisker` | git clone |  | Windows-native Shadow Credentials (writes msDS-KeyCredentialLink) — the on-host counterpart to pywhisker. |
| SharpSCCM | `sharpsccm` | git clone |  | SCCM/MECM recon and abuse (NAA/credential extraction, client-push coercion) — Windows (.NET). |
| CMLoot | `cmloot` | git clone |  | Mines SCCM distribution-point shares for files and credentials (Python port). |
| DSInternals | `dsinternals` | download |  | Offline NTDS.dit parsing and AD credential/attribute analysis (PowerShell module, Windows). |
| ADCSTemplate | `adcstemplate` | git clone |  | PowerShell module to export/create AD CS certificate templates — handy for standing up (or studying) vulnerable templates in a lab. |

### Privilege Escalation (`privesc`) — 8

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| PEASS-ng (linPEAS/winPEAS) | `peass_ng` | git clone | N | The canonical automated priv-esc enumeration pair — linPEAS.sh runs as-is, winPEAS ships prebuilt .exe binaries in the same repo. |
| pspy | `pspy` | download |  | Root-less Linux process/cron monitoring — catches scheduled-task and cron-based privesc paths without needing privileges to view them. |
| linux-exploit-suggester | `linux_exploit_suggester` | git clone |  | Suggests known local-privesc kernel/CVE exploits based on the target's kernel version and installed packages. |
| Seatbelt | `seatbelt` | git clone |  | .NET Windows situational-awareness/privesc-check tool (GhostPack) — patch level, AV, autologon creds, tokens, etc. |
| PrivescCheck | `privesccheck` | git clone |  | PowerShell equivalent of winPEAS/PowerUp — useful on hosts where dropping a .NET binary is too loud. |
| Set-UserRights.ps1 | `set_userrights` | git clone |  | PowerShell to enumerate/assign Windows user-rights assignments (e.g. grant SeBackup/SeImpersonate) for privesc. |

### Command & Control / Shells (`c2`) — 11

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| Penelope | `penelope` | pipx | M | Modern netcat replacement / shell handler for RCE post-exploitation — auto-upgrades shells, logging, more. |
| Sliver C2 | `sliver` | apt | M | Full-featured, open-source C2 framework (Cobalt Strike-style implants, cross-platform). |
| rlwrap | `rlwrap` | apt | M | Readline wrapper — gives raw netcat shells command history and arrow-key line editing before you upgrade them. |
| PHP Reverse Shell | `php_reverse_shell` | download | M | Single-file PHP reverse shell script for web app RCE / file upload exploitation. |
| Chisel | `chisel` | download | N | Single-binary fast TCP/UDP tunneling over HTTP — pairs with Ligolo-ng for pivoting into hosts already reached via C2. |
| Donut | `donut` | git clone |  | Converts PE/.NET assemblies into position-independent shellcode — used to build custom Sliver stagers/loaders. |
| Evilginx | `evilginx` | git clone |  | Reverse-proxy phishing framework for session/token capture (bypasses simple MFA) — often the initial-access step feeding a C2 op. |
| pypsrp | `pypsrp` | custom |  | Python PowerShell Remoting Protocol client (WinRM over NTLM/Kerberos/CredSSP) — installed into its own venv since it is a library, not a CLI. |
| Hydra | `hydra` | apt | N | THC-Hydra parallel network login brute-forcer (RDP/WinRM/SSH/HTTP and many more). |

### Pivoting & Tunneling (`pivot`) — 4

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| Ligolo-ng | `ligolo_ng` | download | M | Tunneling/pivoting tool using TUN interfaces — reach internal networks through a compromised host. |
| rdp2tcp | `rdp2tcp` | git clone |  | Tunnels TCP forwards over an existing RDP virtual channel — pivot through a host you can only reach via RDP. |
| Remmina | `remmina` | apt | N | GTK remote-desktop client with saved profiles — RDP (via FreeRDP), VNC, SSH and SPICE. |
| xfreerdp3 (FreeRDP 3) | `xfreerdp3` | apt | N | FreeRDP 3 command-line RDP client — scriptable, /pth pass-the-hash (Restricted Admin), drive redirection. |

### Reconnaissance & Scanning (`recon`) — 8

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| Naabu | `naabu` | go install (+ libpcap-dev) | N M | Fast Go-based port scanner from ProjectDiscovery — built for chaining into other recon tools. |
| masscan | `masscan` | apt | N | Internet-scale async TCP port scanner — scans whole ranges in minutes (needs root/raw sockets; keep --rate sane on a client network). |
| Gobuster | `gobuster` | apt | N | Fast Go-based directory/DNS/vhost brute-forcer. |
| Dirsearch | `dirsearch` | apt | M | Directory/file brute-forcer for web content discovery. |
| SMB_Killer.py | `smb_killer` | download | M | Forces SMB signing-off targets to respond, useful for relay-attack setup validation. |
| UDPz | `udpz` | git clone | M | Docker-based UDP service scanner/prober — installs a native-feeling 'udpz' wrapper command backed by a container. |
| RustScan | `rustscan` | download |  | Ultra-fast Rust port scanner that pipes open ports straight into nmap for service/script scanning. |
| Nessus Essentials | `nessus` | download |  | Tenable Nessus vulnerability scanner (web UI at https://localhost:8834) — best-effort install of the latest Debian amd64 build + nessusd service. |

### Web & File Transfer (`web`) — 1

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| Updog | `updog` | pipx | M | SimpleHTTPServer replacement with upload support, ad hoc SSL, and basic auth — quick file transfer during engagements. |

### Windows Post-Exploitation Binaries (`winpostex`) — 3

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| Mimikatz | `mimikatz` | download | M | Credential extraction tool for Windows (LSASS dumping, Kerberos ticket abuse, etc.). |
| LaZagne | `lazagne` | download | M | Retrieves passwords stored locally on a Windows host (browsers, WiFi, mail clients, etc.). |
| Sysinternals Suite | `sysinternals` | download | M | Microsoft's official Windows admin/troubleshooting toolset — useful for living-off-the-land style operations. |

### Cloud (AWS) (`cloud`) — 2

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| AWS CLI | `aws_cli` | download |  | Official AWS command-line tool — credentials/session setup that Pacu and most AWS attack tooling build on top of. |
| Pacu | `pacu` | git clone |  | AWS exploitation framework (Rhino Security Labs) — enumeration, privesc, persistence, and exfil modules against an AWS account. |

### OPSEC (`opsec`) — 1

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| proxychains-ng | `proxychains_ng` | apt | N | Force any TCP client through a SOCKS/HTTP proxy chain — routes tools through your pivots/C2 egress. |

### System & Quality of Life (`system`) — 3

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| Sublime Text | `sublime_text` | apt |  | Text editor, useful for quick script edits/report writing outside a full IDE. |
| Terminator | `terminator` | apt |  | Multi-pane terminal emulator — split/tile many tool sessions side by side in one window. |
| System Update (reminder) | `system_update` | custom |  | Not automated on purpose — prints the commands to run yourself: apt update/upgrade + updatedb. |

### System Optimization (VM/Bare-Metal) (`optimize`) — 3

| Tool | Key | Method | Tags | What it does |
|---|---|---|---|---|
| VM Guest Tools | `vm_guest_tools` | apt |  | Installs the guest-additions package matching the detected hypervisor (VMware/VirtualBox/QEMU-KVM). No-op on bare metal. |
| Disable Power Management | `disable_power_mgmt` | custom |  | Disables screen blanking/suspend/lock on GNOME or XFCE — keeps long-running engagement sessions from locking the screen. |
| Silence PC Speaker | `silence_pcbeep` | custom |  | Blacklists the pcspkr kernel module so terminal bells stop making noise. |

### What `newvm` (option N) installs from this catalog

`NEWVM_TOOLS`: `impacket_stable`, `impacket`, `netexec`, `peass_ng`, `chisel`, `proxychains_ng`, `amass`, `sqlmap`, `hydra`, `wfuzz`, `ffuf`, `gobuster`, `enum4linux_ng`, `theharvester`, `plumhound`, `remmina`, `xfreerdp3`, `masscan`, `naabu`.
After the system fixes and base packages, `sys_newvm_tools` runs
`install_tool` on each of these; then, if you answer yes, `sys_my_toolset`
does the same for every key in `MY_TOOLSET`. A tool in both lists is simply
skipped the second time.


---

## 13. Uninstall

`./redforge uninstall <tool>` (also `<category> <tool>`; in the menu, `U` on the main screen asks for a tool name or key, and `u<number>` inside a category removes that tool)
reverses an install using the tool's own `TOOL_CHECK`, shows a plan, and asks
before touching anything. `--yes` skips the prompt (needed when not on a TTY),
`--dry-run` only prints the plan. The code is `uninstall_tool`,
`_uninst_plan`, `_uninst_rm` and `_uninst_path_ok`.

`_uninst_plan` turns each present check token into an action:

| Check token | Action |
|---|---|
| `apt:<pkg>` | `sudo apt-get remove -y` (never purge, never autoremove) |
| `pipx:<name>` | `pipx uninstall <name>` |
| `file:<path>` | `rm -rf` the path (for `…/.git` the clone's folder) |
| `cmd:<bin>` | a user-installed binary is deleted; a binary inside a pipx venv becomes `pipx uninstall`; a distro-owned binary becomes `apt remove` of the owning package (`dpkg -S`) |
| `func:` | BloodHound: apt package plus the docker-compose folder (stack stopped, volumes kept). VM guest tools: reported only |

**Safety rails**
- Deletion is allowed only inside `$TOOLS_DIR`, `~/.local/bin`, `~/.local/share`,
  `~/go/bin`, `~/.cargo/bin` and `/usr/local/bin`. The shared folders
  `windows-bins`, `windows-scripts` and `shells` themselves are never removed,
  only individual files inside them. Anything else is printed as `manual` and left alone.
- Before an apt remove, `apt-get -s remove` simulates it. The step is skipped
  if it would remove a `kali-*`/`parrot-*` metapackage, more than 8 packages,
  or any package outside the tool's own family (`remmina-*` may go with
  `remmina`, but `python3-httpx` taking `hexstrike-ai` with it is refused).
- Symlinks in `~/.local/bin`, `/usr/local/bin` and `~/go/bin` that pointed into
  a removed folder are deleted too.
- After removal the install check runs again; if the tool is still detected
  (for example a `manual` item), it says so and returns non-zero.

**Check fixes made while building this.** `httpx` used to be detected via
`cmd:httpx`, which matched Python's own `httpx` CLI from `python3-httpx`; it now
checks `httpx-toolkit` or `~/go/bin/httpx`. Penelope's pipx name is
`penelope-shell-handler`, not `penelope`.

---

## 14. Unattended runs, logging and sudo handling

Added so `newvm` can run unattended on a fresh VM and so a long run leaves a
record. All of it is near the top of the script (the helpers) or in
`sys_new_vm_setup`.

**`sudo` shim.** `sudo()` is a function (exported, so `bash -c '… sudo …'`
steps inherit it). For `apt-get`/`apt` it runs
`env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get -o DPkg::Lock::Timeout=300 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold …`;
for `dpkg` it adds the same env; flags (`sudo -v`, `-n`, `-u`) go to the real
sudo; and when already root it just runs the command. Because it shadows
`sudo`, checks for the real binary use `type -P sudo`, not `command -v sudo`.

**Lock wait.** `apt_wait_lock` polls `fuser` on the dpkg/apt lock files for up
to 5 minutes before the first tool install, `apt update` and `fix-missing`.

**`--yes` (`ASSUME_YES`).** Also accepted as `-y` and `--auto`. `_ask_yn`
returns its default answer; `sys_new_vm_setup` skips the "Proceed?" prompt,
installs the personal toolset and never offers root login; the container-engine
chooser takes its default; the docker-shim replacement prompt stays "no".
`uninstall` already used the flag to skip its confirmation.

**Run log.** `rf_log_open` creates `~/redforge-logs/redforge-<time>.log` on the
first real `run_step` (never in dry-run, never for read-only commands).
`run_step` records OK/FAIL, the step name and its captured output (last 200
lines on success, everything on failure) and appends failures to `RUN_FAILED`.
`info`/`warn`/`error`/`step` also append once the log exists. The EXIT trap
prints the log path.

**End-of-run report.** `report_begin` clears `RUN_FAILED` and turns on tool
tallying; `run_report` prints the tool summary, the failed steps and the log
path, and returns 1 if anything failed. It is called by `sys_new_vm_setup`,
the `fix-missing` and `my-toolset` commands and menu option `F`, so the exit
code of `./redforge newvm` reflects failures.

**Sudo re-launch.** After argument parsing, if the script is root, `SUDO_USER`
is set to a non-root user and `REDFORGE_REEXEC` isn't set, it execs itself as
that user (`sudo -u <user> -H env REDFORGE_REEXEC=1 …` with the original
arguments). A real root login (no `SUDO_USER`) and `identity` are left alone.

**Uninstall failures.** `uninstall_tool` now tracks every removal step and
reports "uninstall incomplete" instead of success when one fails, even if the
install check no longer matches (a half-deleted folder can lose its `.git`).

## 15. Pinned and verified downloads

Fragile downloads — GitHub release binaries, raw scripts, `git clone`s, `pipx git+` installs, `go install`s and apt signing keys — are pinned in **`redforge.pins`** (plain data next to the script, never executed; override with `REDFORGE_PINS`). Every pinned file is fetched from an immutable URL (release tag or commit) and its **sha256 must match**, otherwise nothing is installed and the run exits non-zero. Git repos are checked out at the pinned commit, Go packages are installed at the pinned version (Go also verifies module hashes against sum.golang.org), and apt keys must match a pinned fingerprint.

| Command / flag | What it does |
|---|---|
| `./redforge pins list` | Show every pin |
| `./redforge pins check` | Verify every pin still resolves (URLs alive, commits/versions exist, key fingerprints unchanged) |
| `./redforge pins update [--missing] [filter]` | Re-resolve pins to what upstream serves **now** — review the diff before trusting it (a `.bak` is kept) |
| `--latest` | Ignore pins for this run; downloads are checked against GitHub's own release digest when it publishes one |
| `--strict` | Refuse any download that has no pin/checksum to check it against |
| `--allow-unverified` | Allow running an unpinned vendor install script (it is never piped to a shell — you see its sha256 and approve it first) |

Honest limits: hashes are **trust-on-first-use** as of the day they were pinned (GitHub-recorded digests were used where the release had them, e.g. PEASS-ng; older releases were hashed on download). A pin proves "same bytes as when pinned", not "safe". Items that change constantly on purpose (Sysinternals, AWS CLI, Chrome, Kali keyring) are listed as `rolling`. Anything installed without a pin is listed at the end of the run and in the log. Sliver now installs from apt when available instead of `curl | sudo bash`.

## 16. CI

`ci/run-tests.sh [static|cli|ui|network]` is the single entry point (see README → *Tests & CI*).
`.github/workflows/ci.yml` runs **static** on Ubuntu, then **cli + ui** inside `kalilinux/kali-rolling`
(and `parrotsec/core`, non-blocking) on every push and pull request, and the **network** group
(real git/pipx/Go updates, real Nim + Rust installs with Linux and Windows test builds, `pins check`
and `ci/pins-verify.sh`) weekly and on demand.

`ci/pins-lint.sh` is offline: it validates the format of `redforge.pins` and fails when the script downloads something with no pin, or reintroduces a bare `wget`, `git clone`, `go install …@latest` or `curl | bash`. A red weekly run usually means an upstream moved or changed a file, not that your commit broke something — review it, then `./redforge pins update <filter>`.

## 17. Bare metal and CPU architecture
### Bare-metal safety

Nothing that weakens or reconfigures the machine runs silently on real hardware. On bare metal
these ask first and default to *no* (and `--yes` keeps the *no*): `mitigations=off` (grub),
disabling sleep/lid/screen lock, SMBv1 client support (`smb.conf`), the legacy-SSH-algorithms
client config, and the optional NVIDIA driver / TLP / Wi-Fi-injection drivers. `/etc/fstab` is never
edited on bare metal (and `binfmt_misc` is left alone when systemd already mounted it). Files that
are edited get a one-time `*.redforge.bak` copy next to them. To opt in deliberately use
`./redforge fix grub|smb|ssh` — running the fix yourself counts as consent. Identity changes warn
that there is no VM snapshot to roll back; `newvm` prints what it will and won't touch, and
`./redforge hardware` offers Timeshift.

### CPU architecture
 Prebuilt binaries are picked per architecture (`doctor` shows it). On
**arm64**, bloodhound-cli, RustHound-CE, Chisel, Ligolo-ng and the AWS CLI use their arm64 builds
(each pinned and checksum-verified); GoPhish, Nessus and RustScan's upstream `.deb` have no ARM
build and are skipped with a hint (RustScan installs from apt when the distro carries it).
`REDFORGE_ARCH=arm64` forces the arm64 selection logic for testing on an x86 box.

**NVIDIA GPUs.** The optional NVIDIA step installs `nvidia-driver`, `nvidia-opencl-icd` and
`nvidia-smi` (enough for hashcat; Kali's repo has no CUDA toolkit package). It is the riskiest step on real
hardware: the driver is built against the running kernel and replaces the GL stack, and with Secure Boot on
the module must be signed (MOK enrollment). Parrot is not documented as Secure-Boot-signed, and its repo
pins an older driver, so forum reports of black screens/login loops after installing it are common —
take a snapshot first, know how to reach a TTY (Ctrl+Alt+F3), and answer *no* unless you need GPU cracking.

## 18. What v3.2 added

### Output
- One vocabulary for every message: `info` ✔, `warn` ▲, `error` ✖, `step` ›,
  `skip` ○, plus `section` (a full-width `━━ Title ━━` stage heading), `kv`
  (an aligned status row) and `note` (an indented hint).
- `spinner` takes the step's log file and shows the elapsed time and the newest
  line the command printed; `run_step` passes it automatically. A failed step
  prints its last 40 lines in a frame; the full output is in the run log.
- `ui_draw` pads labels by characters, not bytes, so labels containing `·` or
  `…` keep the right-hand column aligned.

### Paths
- `TOOLS_DIR` honours `REDFORGE_TOOLS_DIR`.
- `go_bin_dir` / `GO_BIN`: where `go install` really writes (`go env GOBIN`, else
  the first `GOPATH` entry + `/bin`). Every Go tool check, the uninstall
  allow-list and the update code use it instead of `~/go/bin`.
- At start-up the script appends `~/.local/bin`, `GO_BIN`, `~/.cargo/bin`,
  `~/.nimble/bin` and Nim's `current/bin` to its own `PATH` (appended, so system
  tools still win), so `cmd:` checks see tools installed earlier in the run.

### Shell PATH block (`shell_paths_install`)
- `shell_paths_block` renders the block; `_rc_without_block` (awk) strips an old
  one and trailing blank lines, so re-rendering is byte-for-byte identical when
  nothing changed (then the file isn't touched at all). A changed file gets a
  `.bak.<ns>` copy first. Only `~/.zshrc` and `~/.bashrc` are touched, and
  `~/.zshrc` only if it exists or zsh is installed.
- Inside the block: `_rf_add` appends `~/.local/bin` and the Go dir; `_rf_first`
  prepends Nim; `~/.cargo/env` is sourced (rustup's own file); pipx completion via
  `register-python-argcomplete`, in zsh only once `compdef` exists. It ends with
  `true` so `source ~/.zshrc && …` chains keep working.
- The old `go_path_to_zshrc` / `sys_go_pipx_path` (which appended a raw `export
  PATH` line each) now just call `shell_paths_install`. It prints once per run.

### Toolchains (`cmd_toolchain`, `tc_*`)
- `tc_apt_need` installs only missing apt packages and asks for sudo only then;
  `mingw-w64` counts as present when `x86_64-w64-mingw32-gcc` is.
- pipx: `pipx_broken` runs each venv's `bin/python -c ''` to find apps broken by
  a Python upgrade; `tc_pipx_repair` reinstalls just those with
  `pipx reinstall --python python3`. `pipx_count` counts venv directories,
  because `pipx list` hides broken apps.
- Rust: `rustup-init` comes through `rf_dl` (pinned `dl` entry; `_resolve_dl`
  knows how to re-pin it from `release-stable.toml`) and must be saved under the
  name `rustup-init` — rustup picks its mode from its own file name. It runs with
  `--no-modify-path` because the PATH block handles the shell. `rust_env` puts
  `~/.cargo/bin` first for cargo calls; otherwise cargo resolves apt's
  `/usr/bin/rustc`, which has no Windows target.
- Nim: `NIM_VERSION` + `nim_url` → pinned tarball, unpacked to
  `~/.local/share/nim/nim-<ver>` with a `current` symlink (`ln -sfnT`; a real
  folder in its place is moved aside first). `tc_nim_packages` validates names
  and skips installed ones; `tc_nim_verify` and `tc_rust_verify` compile a Linux
  binary and a Windows `.exe` in a temp dir and check the result with `file`.

### System upgrade (`cmd_upgrade`, `upg_*`)
- `upg_preflight` (disk, repo entry, held packages, interrupted dpkg, lock),
  `upg_refresh` (apt-get update; on Kali a signature error re-runs
  `sys_kali_signingkey` and retries), `upg_plan` (parses
  `apt-get -s full-upgrade` for `Inst`/`Remv` lines, the new `linux-image-*`, a
  `python3` minor change, and sums `--print-uris` sizes), `upg_show_plan`,
  `upg_apply` (full-upgrade → autoremove --purge → autoclean → headers for the
  newest kernel → pipx repair), `upg_after` (reboot needed? old kernels).
- Removals need a typed `yes`; non-terminal runs need `--yes`; `--check` stops
  after the plan.

### Menus
- Main menu groups: Setup · Tools by category · Keep current · Dev toolchains ·
  System & more. `toolchain_menu_ui` and `nim_pkg_picker` (multi-select, missing
  packages pre-ticked; Esc goes straight back).
- System menu: the new upgrade and its preview; the old "upgrade + headers +
  guest additions" fix is still there as *Re-sync kernel headers + guest
  additions* (`fix headers`).
- Plain menu: `K` upgrade, `V` preview, `L` toolchain status.

## 19. What v3.3 and v3.4 added

- **Prompt picker** (`./redforge shell`): six styles (`classic` default,
  `exegol`, `hud`, `minimal`, `powerline`, `starship`), eight color themes,
  nine Starship presets and four extras (`helpers`, `zoxide`, `eza`+`bat`,
  `atuin`). Every picker screen shows a live preview rendered by zsh. Details in
  [section 9](#9-shell-setup--zsh-prompt-styles-color-themes-extras).
- `./redforge shell styles` prints every style and theme; `--style`, `--theme`,
  `--preset` and `--extras` skip the picker.
- **Legacy blocks migrated:** `.zshrc` files set up by older versions of the
  script (older marker names and `# redforge-exegol-prompt-*`)
  get their blocks replaced instead of a second prompt stacked on top.
- **`.zshrc` safety check:** after writing, `zsh -n` must pass, or the backup is
  restored and the failed version kept as `~/.zshrc.failed`. Because `zsh -n`
  wrongly rejects a line that starts with `! cmd`, a failure only counts if the
  file parsed before the change; generated code never starts a line with `!`.
- **`ensure_sudo`** checks `sudo -n true` before `sudo -v`. With passwordless
  sudo granted by an extra rule, `sudo -v` still asks for a password while the
  user also matches the default `%sudo … ALL` line (sudoers `verifypw=all`).
- **`tc_apt_need`** treats a package as present when its command exists
  (`nc` from netcat-traditional, `batcat`, `starship`, …).
- **Hostname:** `id_set_hostname` falls back to `/etc/hostname` + `hostname`
  when `hostnamectl` is missing or fails, and `identity init` stops before
  creating any account if the hostname can't be set.
- **`ci/container-e2e.sh`** + CI job `e2e` (Kali and Parrot): full test suite,
  the identity flow for real (the default user builds the shell → init →
  rename → cleanup), then Starship and every extra installed for real.
  Verified on Kali Rolling and Parrot Security 7.5 (echo): 38/38 each. After
  the rename the new user had the same UID/GID, the same groups (`dialout`,
  `sudo`, `plugdev`, `wireshark`), working sudo, the files, zsh as login shell
  and the prompt `┌──(a9u3ybacyb3r💀SithStalker)-[~]`.
- Parrot is no longer "experimental" in the CI smoke job.
- **3.3.1 — themes and Starship:** the themes were replaced with
  high-contrast palettes (`matrix` green on black, `red-team`, `blue-team`,
  `purple-team`, `cyberpunk`, `blood`, `ghost`, plus `kali-red` default,
  `dracula`, `tokyo-night`). Powerline draws user💀host / path / venv / ✘
  status segments in the theme's colors. Starship can use any RedForge theme
  (generated config) or its own presets; `jetpack` and `pure-preset` were
  dropped as hard to read. The Starship preview bug (`starship preset -o` on an
  existing temp file) is fixed. `shell styles` and the picker offer to install
  `starship`, `fonts-powerline` and `fonts-nerd-symbols` when a preview needs
  them; fonts are detected by glyph, not name. Preview "busy" directory is
  `/tmp/engagements/acme`.
- **3.3.2 — typing colors and matrix:** `prompt_hl_styles <theme>` defines
  zsh-syntax-highlighting styles (command/alias/builtin/function/arg0,
  precommand, separators, flags, existing paths, strings, unknown command in
  red) and `ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE` per theme; `prompt_hl_code`
  writes them into the prompt block (after Kali's own `ZSH_HIGHLIGHT_STYLES`
  lines, so they win); `prompt_hl_sample` draws a typed command in the
  preview. Themes with a red frame/host keep commands, flags and separators
  out of red; a cli test enforces it. `matrix` is now dim frame 28, user 46,
  host 157, path 194, venv yellow 226, typed commands white; applying it
  installs `/usr/share/qtermwidget6/color-schemes/RedForge-Matrix.colorscheme`
  (pure black) and switches QTerminal to it when QTerminal isn't running
  (backup of `qterminal.ini`), otherwise prints where to select it.
  Typing colors then switched to Kali's own pattern for every theme: command
  and flags in one color, existing paths bold, quoted text yellow, separators
  in a second color; `kali-red`/`red-team`/`blood` use Kali's exact colors
  (green / yellow / blue), the others their palette. The main menu gained
  "Preview all styles and themes" (the `shell styles` view, paged with
  `less -R`, `q` returns to the menu).
- **3.4.0 — RedForge look + identity in the main menu:** the script's own
  colors are now a forge palette — crimson brand and selected row (196),
  ember-orange headings and prompts (208), warm pale secondary text (223),
  green success, yellow warnings, coral errors (always with ✘). The banner
  and the menu header show a large block-letter logo, RED in crimson and
  FORGE in fire tones, when the terminal is at least 70 columns (and 32 rows
  for the menu); smaller terminals and piped/`NO_COLOR` output keep the
  one-line title. The header now also shows `user@hostname`. **Identity**
  moved up to the main menu's SETUP section (it is still in System &
  maintenance) and its screen is now arrow-key driven: status (user,
  hostname, home, default account, next step), a guided entry that names
  the next stage, **Change hostname only**, and the three stages. The
  numbered version remains for `--plain`.
  **Change username** (`identity username`) runs the same three stages
  with the hostname question skipped (stage 1 keeps the current hostname).
  Stage 1 now also records the account being renamed (`RF_OLD_USER` in
  `/etc/redforge.conf`), and while the plan waits, status and the guided
  entry say "log in as '<temp admin>'". The container e2e runs the
  username-only flow end to end (hostname unchanged; UID, groups, home and
  files kept; temp admin removed).
  **Leftover old-home paths** (`identity fix-paths [old]`, menu Identity →
  "Fix leftover /home/kali paths", and automatically in stage 3 when
  `RF_OLD_USER` is known): `id_old_ref_files` greps (`-I`, text only, <2 MB)
  depth-1 dotfiles plus `~/.config`, `~/.local`, `~/.ssh` — skipping Trash,
  browser profiles, `~/.config/redforge`, `.git`, `*history` and `*.bak*` —
  for `/home/<old>` followed by `/`, end of line or a non-name character (so
  `/home/kalix` doesn't match); `id_old_ref_links` finds links into the old
  home. Lists them, asks, tars them to
  `~/.config/redforge/old-home-paths-<date>.tar.gz`, then `sed -E` rewrites
  each; links are re-pointed with `ln -sfn`. `qterminal.ini` while QTerminal
  runs → a detached waiter rewrites it right after the last window closes;
  XFCE channel files while xfconfd runs → `xfconf-query` per property.
  Refuses when `/home/<old>` still exists. Without an old name it uses
  `RF_OLD_USER`, else kali/parrot when that account is gone and something
  still references it. Tests: `ci/helpers/fix-old-paths.sh` (scratch home,
  fake QTerminal, look-alike path, Desktop/history/backups untouched); the
  container e2e plants a QTerminal bookmarks path and a `~/.zprofile` PATH
  line before each real rename and checks stage 3 rewrote them.
  **Wallpaper + login background** (`wallpaper [image|restore]
  [--desktop-only|--login-only]`, menu SYSTEM & MORE): images ship in
  `assets/wallpapers/` next to the script (`Sith-Darkside-Hacker.png`). The
  image is installed to `/usr/share/backgrounds/redforge/` (644). Desktop:
  XFCE sets every `/backdrop/.../last-image` property (created per monitor
  from `xrandr` on a fresh profile) with `image-style` 5 (zoomed); MATE,
  GNOME (`picture-uri` + `-dark`) and KDE are supported too. The previous
  wallpaper is saved in `~/.config/redforge/wallpaper.prev`. Login: the GTK
  greeter's `[greeter]` section (or Slick's `[Greeter]`) gets
  `background = <image>` and `user-background = false` /
  `draw-user-backgrounds = false`, replacing commented lines, keeping every
  other setting, with a first-run backup `<file>.redforge.bak`. `restore`
  reverts both. Either half alone: `--desktop-only` / `--login-only` for
  apply and for `restore` (`wp_restore both|desktop|login`; flags may come
  before or after `restore`). In the menu, picking an image (or Restore)
  opens `wp_target_menu` — "Desktop wallpaper + login screen", "Desktop
  wallpaper only", "Login + lock screen only" — and `wp_target_apply` runs
  `cmd_wallpaper` with the matching flag (this replaced the old [Y/n]
  confirmation). Container e2e: a real apply under `dbus-run-session` with
  xfconfd and a Kali-style greeter file, then restore, then each half alone
  (apply + restore) checking the other half is untouched.
  `newvm` asks "Also set the RedForge wallpaper … [Y/n]" right after
  Proceed (only when an image ships and the run is interactive, not
  `--yes`/dry-run) and runs `cmd_wallpaper` after the installs and before the
  report; no → a note and the setup continues; a failed step → a warning and
  the setup continues. The menu's "Use another image…" (`wp_ask_path`)
  asks for the full path, re-asks on a folder, a missing file or a
  non-image, strips pasted quotes, and Enter on empty cancels. Tests:
  `ci/helpers/newvm-wallpaper-question.sh` runs the real `sys_new_vm_setup`
  under `script` with the installs stubbed (yes, no, failure); the UI test
  drives the path prompt.
  **Terminal background** (`terminal [theme|black|kali|<theme>]
  [--transparency 0-100]`, menu SYSTEM & MORE): generalises the old
  matrix-only QTerminal scheme. `TERM_BG`/`TERM_FG` hold a background and
  text color per prompt theme plus `black`; `qterm_scheme_text` writes a
  `RedForge-<Theme>` scheme (Opacity=1, one readable 16-color palette;
  `RedForge-Matrix` is byte-identical to before). `term_set` edits
  `colorScheme` + `TerminalTransparency` inside `[General]` of
  `qterminal.ini` (`qterm_ini_set`, awk, adds missing keys inside the
  section), backing it up first and remembering the first non-RedForge
  values in `~/.config/redforge/terminal.prev` for `kali`. A running
  QTerminal rewrites its settings on exit, so then a detached `setsid`
  waiter (pid in `qterminal-pending.pid`, replaced by a newer choice) waits
  for the last `qterminal` process to exit and writes the keys right after.
  `shell_terminal_scheme` (after `shell`) re-tints automatically when a
  RedForge background is in use, keeps matrix → pure black, otherwise
  prints a hint. Menu: `term_menu_ui` (match theme / pure black / Kali
  default / any theme's tint) → `term_pick_transparency` (0/10/20/35).
  Tests: `ci/helpers/terminal-ini.sh` runs the real functions on a scratch
  ini with a fake `qterminal` process (closed → written at once; open →
  written right after it exits); cli dry-run tests; UI test.
  **Shell fixes — 3.5.0:** `shell_timing_code` redraws the prompt from a
  `line-finish` hook (needs `zmodload zsh/zle` first, or the hook silently
  isn't added) and sets `RF_STAMP`/`RF_DUR`; `zle reset-prompt` keeps `%?`.
  `shell_target_code` shares `$TARGET` through `/run/user/<uid>/redforge-target`
  (synced in precmd, preexec and line-finish; value checked on write and read).
  `shell --root` re-runs the script through sudo as `shell __root style …`, so
  root's file goes through the same code with `RF_ROOT_VARIANT` (red user).
  `shell_strip_legacy` writes through symlinks and leaves a block without an
  end marker alone (it used to delete to the end of the file);
  `shell_backup_zshrc` keeps the original plus the 5 newest. Tests:
  `ci/helpers/shell-live.py`, group `ci/run-tests.sh shell`.
  **Bash, tmux, PowerShell — 3.5.0:** `src/22-shell-more.sh`, one block per
  file (`redforge-bash|tmux|pwsh`), `ALSO=` in `shell.conf`. Bash: the prompt is
  built in a `PROMPT_COMMAND` *array* entry (Kali's `~/.bashrc` overwrites the
  plain variable after the first prompt); names go into `PS1` as variables, never
  as text, or bash would run a `$(…)` in a folder name; `PS0` starts the timer and
  prints the Enter time; a `DEBUG` trap syncs the target only if there is none.
  PowerShell: the Enter key handler stamps through `InvokePrompt`, which needs
  `ExtraPromptLineCount` and a prompt that doesn't wrap (`RF_Fits`). tmux: the
  status bar runs `~/.config/redforge/tmux-status.sh`; its output may never hold a
  `#`. Tests: `ci/helpers/shell-more-live.py` reads real screens through a private
  tmux server.
  **Engagement tools — 3.5.0:** `src/24-engage.sh`, extras `engage` and
  `safehist`. `engage.py` (written to `~/.config/redforge/`) does the file work;
  the shells only read `/run/user/<uid>/redforge-engage` (name, folder, domain,
  recording) from `rf_target_sync`, so it follows the target's hooks. Saved values
  live in `<folder>/engagement.conf`: parsed and checked, never executed.
  Recording wraps the terminal in `script`; the inner shell prints an invisible
  mark (`OSC 7757`, with a random id a remote host can't guess) before and after
  each command and writes the command itself to `logs/*.cmds`. `engage transcript`
  cuts the output out between marks and replays cursor movement. When recording
  must stop or the client changes, the inner shell writes its folder to `*.back`
  and exits at the next prompt; with background jobs it waits, so none is killed.
  The start code must stay the last line of the block. Bash: the `S` mark goes
  after the Enter time in `PS0`; recorded shells empty `HISTCONTROL` and drop
  spaced and repeated entries themselves, so the log has every command.
  `shell_secret_res` holds the patterns once, in a form zsh, bash and .NET all
  accept. zsh returns 2 from `zshaddhistory`, bash runs `history -d` before
  `history -a`, PowerShell returns `MemoryOnly`. Tests: `ci/helpers/engage-live.py`.
  **What the prompt shows — 3.5.0:** `--show` / picker screen 3. The generated
  code is the same for every choice: `RF_SHOW` holds the parts and `rf_parts`
  (zsh, bash) or `$parts` (PowerShell) returns them as kind, color, text; each
  style only decides how to draw one. In Starship the parts are modules in the
  `format` line. `rf_git` reads `.git/HEAD` itself: running git in a hostile
  repository can start programs from its config. The branch name is reduced to
  `A-Za-z0-9._/-`. `report` shows no user, host or folder and sets a neutral
  window title. Tests: `ci/helpers/prompt-parts.py`.
  **Compact history — 3.5.0:** `shell_compact_code`. The `line-finish` hook swaps
  `PROMPT`/`RPROMPT` for the short form and calls `zle reset-prompt`; `preexec`
  puts them back before the command runs, so a prompt you set yourself wins, and
  `precmd` does it after an empty line.
  **Your own theme — 3.5.0:** `custom_theme_set` adds `custom` to the theme
  tables at run time. `CUSTOM="<base> <10 numbers>"` in `shell.conf` is checked
  number by number. Typing colors come from the base unless the matching color
  was changed, and never become red. `color_num` reads numbers, names and
  `#rrggbb`. In the UI, `UI_LRFN` is called for ←→ so a screen can change the
  highlighted row in place. Tests: `ci/helpers/prompt-parts.py`,
  `t_shell_own_colors` in `ci/ui_tests.py`.
  **VPN drop warning — 3.5.0:** `src/23-shell-tools.sh`. `rf_vpn` writes this
  boot's id to `/run/user/<uid>/redforge-vpn` when it sees a VPN; no VPN while
  the file holds the current id means it dropped. `vpnok` deletes the file. The
  same logic exists for sh (tmux status, Starship) and PowerShell. A sudo root
  shell reads the user's file but never writes it.
  **Matching colors — 3.5.0:** extra `toolcolors`, same file.
  `shell_toolcolors_pick` derives a few roles from the theme's typing colors
  (never red), and `LS_COLORS`, `EZA_COLORS`, `FZF_DEFAULT_OPTS` and a bat theme
  are written from them. In `RedForge.tmTheme`, `#NN000000` means terminal color
  number NN. bat reads themes from a cache and refuses one made by another
  version, so `rf_bat_sync` compares bat's path, date and size in each new
  shell and rebuilds the cache after an update. Tests: `t_vpn`, `t_vpn_sh` and
  `t_colors` in `ci/helpers/prompt-parts.py`.
  **Examples in the previews — 3.5.0:** `preview_vpn_down`, `preview_compact`
  (runs the real `rf_compact`) and `preview_toolcolors`, shown by the picker's
  header for the highlighted row and by `shell styles`.
  **Source layout — 3.5.0:** edit `src/*.sh`, not `redforge`. `ci/build.sh`
  joins them in name order (the numbers) and the static tests fail when the two
  differ. The split is purely textual, so everything below about the single
  script still holds.
  **Retry, move, self-update — 3.5.0:** batches call `pending_add` before they
  start and `install_tool` calls `pending_done` once the tool's check passes, so
  `pending.list` is right even after Ctrl-C or a reboot (`cmd_retry`).
  `cmd_export`/`cmd_import` move plain text files in a .tar.gz; import streams
  only known names out of the archive (`tar -xO`), runs them through the normal
  parsers, never overwrites a custom tool, and queues missing tools for
  `retry-failed`. `cmd_self_update` fast-forwards a git clone, or downloads the
  main branch, requires `bash -n` to pass, refuses older versions, keeps a
  backup and swaps files in by rename. Also fixed: batch summaries counted a
  freshly installed pipx tool as failed (stale pipx cache).
  Tests: `ci/helpers/move-retry-update.sh`.
  **Speed, names, safety — 3.5.0:** `detect_containers` only reads versions;
  `detect_container_status` (slow `docker info`/`podman info`) runs once, and
  only for `doctor`, the plain dashboard and the engine installer.
  `pipx_cache_load` fills the pipx cache before loops that call
  `tool_status_badge` in `$(…)`, where a cache would be lost.
  `cmd_install`/`cmd_uninstall` take tool names through `resolve_tool_key`
  (key, name, then package/command; ambiguous = refused with suggestions) and
  check every name before installing. Wallpaper restore hands the saved value
  to `gsettings` as is (no `eval`), and the VirtualBox additions installer
  runs from a private `mktemp -d` folder instead of a fixed /tmp name.
  **zsh history repair — 3.5.0** (`fix history`, `sys_fix_history`): zsh stops
  loading at the first NUL byte. The check runs `fc -R` under `zsh -f` with
  `SAVEHIST=0`, because `zsh -ic` rewrites the file on exit and drops the
  damaged entries. The repair works on a copy in the same folder (mode 600,
  never /tmp), falls back to `strings`, only replaces the file once zsh loads
  the copy, and starts over if another shell wrote meanwhile. `doctor` reports
  a corrupt history; new shell setups set `HIST_FCNTL_LOCK`.
  **Custom tools — 3.5.0** (`add-tool`, `custom`, menu "My custom tools"):
  `load_custom_tools` runs just before `load_my_toolset` and overlays
  `~/.config/redforge/custom-tools.conf` on `TOOL_NAME`/`TOOL_DESC`/
  `TOOL_CHECK`/`CATEGORY_TOOLS`, so every feature that walks those tables
  picks the tools up unchanged; `_install_tool_impl` calls `custom_install`
  instead of `install_<key>` for them. The file is INI-style and parsed as
  data, never sourced: keys must be `[a-z][a-z0-9_]*`, checks are limited to
  `apt: pipx: cmd: file:` with a safe character set, built-in keys win, bad
  blocks are reported and skipped, and the file is ignored when it belongs to
  another user or is world-writable. Install lines run with
  `env -C "$TOOLS_DIR" bash -eo pipefail -c`. `custom_normalize` adds `sudo`
  and `-y` to apt; `custom_detect` derives the check from the last installing
  step; `custom_find_dup` compares key, name and check with every tool.
  `custom_write` replaces one block and keeps the rest of the file (mode 600,
  previous version in `.bak`). For custom pipx tools installed from git,
  `outdated` reads the built commit from pip's `direct_url.json`. Tests:
  `ci/helpers/custom-detect.sh` (table of commands → checks), a full
  lifecycle in the cli tests, `t_custom_tools` in the UI tests, and real
  apt/pipx/git installs with update and uninstall in the container e2e.
  **Tool reference** (`docs/manual/tools/tool-reference.md`): per tool — a
  one-line install check rendered from its `TOOL_CHECK` spec (apt → `dpkg -s`,
  pipx → `pipx list --short` with PEP 503 names, cmd → `command -v`, file →
  `test -e`, the two `func:` checks written out), the install commands
  (`build_body`, shared with the category guide), notes, and "If it breaks":
  first aid derived from its own install lines (reinstall apt packages,
  `pipx reinstall`, rebuild the venv / fresh clone, `GOTOOLCHAIN=auto go
  install`, re-download) plus links to common fixes per method (apt, pipx,
  git, go, downloads, Docker) and the RedForge uninstall + install line.
  Generated by `ci/gen-manual-tools.py <transcript> --reference`
  (`ci/gen_tool_reference.py`). Verified: all 120 checks agree with
  `./redforge list` on a machine with 44 tools installed and 76 not. A
  static test fails when a tool is missing or its check changed.
  **Manual guides** (`docs/manual/`): every automated job written out as plain
  commands — `installation/01-new-vm-setup.md` (the `newvm` steps in order),
  `02-dev-toolchains.md`, `03-tools-by-category.md` (all 122 tools),
  `wallpaper/wallpaper-and-login-background.md` and
  `identity/username-and-hostname.md`. The tool guide is generated by
  `ci/gen-manual-tools.py` from a fresh-container dry-run transcript plus
  `redforge.pins` (immutable URLs, SHA-256, pinned commits), with internal
  helpers (`rf_clone`, `rf_dl`, release lookups) written out as shell. The
  static tests `bash -n` every bash block in the guides and check that no
  doc mentions the old project name. The power-management step no longer
  prints "ps: command not found" on systems without procps.

