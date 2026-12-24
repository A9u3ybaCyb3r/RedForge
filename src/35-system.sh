# ═════════════════════════════════════════════════════════════════
# DASHBOARD + SYSTEM / VM SETUP
#
# A boxed status dashboard plus a "System & VM Setup" layer: apt
# maintenance, a full-parity "fix missing" bundle, VM guest tools, a
# fastest-mirror speedtest, and an opt-in (off by default) root login.
# Every mutating step goes through dry_or_run / apt_install, so
# --dry-run stays completely safe here too.
# ═════════════════════════════════════════════════════════════════

DASH_W=64
dash_hr()  { printf '─%.0s' $(seq 1 "$DASH_W"); }
# Pads PLAIN (ASCII) content to a fixed width BEFORE coloring, so the
# box frame always lines up — embedding color inside the padded field
# would throw off %-*s width math on multibyte glyphs.
# pad_to <text> <width> — truncate/pad by CHARACTERS, not bytes, so
# multibyte glyphs (✔ █ ·) don't break the box alignment.
pad_to() {
  local t="$1" w="$2"
  t="${t:0:w}"
  printf '%s%*s' "$t" $((w - ${#t})) ''
}
dash_row() { printf "${CYAN}│${NC} ${GREEN}%s${NC} ${CYAN}│${NC}\n" "$(pad_to "$1" $((DASH_W-2)))"; }
# dash_kv <label> <value> — dim label column, plain value, same fixed
# width trick as dash_row so the right border stays aligned.
dash_kv() {
  local val; val="$(pad_to "$2" $((DASH_W-12)))"
  printf "${CYAN}│${NC} ${DIM}%-9s${NC} %s ${CYAN}│${NC}\n" "$1" "$val"
}
# progress_bar <done> <total> [width]
progress_bar() {
  local d="${1:-0}" t="${2:-0}" w="${3:-24}" f i out=""
  [ "$t" -gt 0 ] 2>/dev/null || t=1
  f=$(( d * w / t ))
  for ((i=0;i<w;i++)); do [ "$i" -lt "$f" ] && out+="█" || out+="░"; done
  printf '%s %d%%' "$out" $(( d * 100 / t ))
}

pauseenter() { read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _; }

# ── input hardening (stop mouse-movement errors) ──────────────
# Terminals with mouse reporting enabled send escape sequences to stdin
# on move/click/scroll; the menu's read() would otherwise pick those up
# and spam "Invalid choice". Turn every common mouse-reporting mode OFF
# so pointer activity never reaches the prompt.
disable_mouse() {
  [ -t 1 ] || return 0
  printf '\033[?1000l\033[?1001l\033[?1002l\033[?1003l\033[?1005l\033[?1006l\033[?1015l'
}

# Read a menu choice robustly: drop mouse reporting, drain any bytes the
# terminal already queued (stray motion/scroll), then read and strip
# leftover ESC/control bytes so a sequence can't be misread as a choice.
# Sets the global `choice`.
menu_read() {
  disable_mouse
  # Drain pre-buffered bytes (stray mouse motion/scroll) ONLY on a real
  # terminal — on piped/redirected stdin a drain would swallow the actual
  # input, so skip it there.
  if [ -t 0 ]; then
    local _drain; read -rst 0.08 -N 1000000 _drain 2>/dev/null || true
  fi
  # On EOF (Ctrl-D, or exhausted piped input) signal the caller to leave
  # instead of spinning on an endless stream of empty reads.
  if ! read -rp "$(echo -e "$1")" choice; then
    choice="__eof__"
    return 0
  fi
  choice="${choice//$'\e'/}"
  choice="$(printf '%s' "$choice" | tr -d '\000-\037')"
}

# Scan every category once WITH a live spinner, so a slow scan (pipx/dpkg
# across ~170 tools) visibly shows progress instead of a frozen screen.
# Sets SCAN_INST, SCAN_TOTAL, and the SCAN_CAT_COUNTS[] array.
SCAN_INST=0
SCAN_TOTAL=0
SCAN_CAT_COUNTS=()
SCAN_DIRTY=1   # 1 = a full rescan is needed (first run, or system changes)
# Rebuild the per-category and grand totals from TOOL_STATE (instant).
recount_from_state() {
  SCAN_INST=0; SCAN_TOTAL=0; SCAN_CAT_COUNTS=()
  local cat key ci ct
  for cat in "${CATEGORY_KEYS[@]}"; do
    ci=0; ct=0
    for key in ${CATEGORY_TOOLS[$cat]}; do
      ct=$((ct + 1)); [ "${TOOL_STATE[$key]:-0}" = "1" ] && ci=$((ci + 1))
    done
    SCAN_CAT_COUNTS+=("$ci/$ct")
    SCAN_INST=$((SCAN_INST + ci)); SCAN_TOTAL=$((SCAN_TOTAL + ct))
  done
}
# Re-check a single tool (called after installing it).
refresh_tool() {
  tool_is_installed "$1" && TOOL_STATE[$1]=1 || TOOL_STATE[$1]=0
  recount_from_state
}
# Full scan — only when SCAN_DIRTY=1; otherwise returns immediately.
scan_tool_counts() {
  [ "$SCAN_DIRTY" = 1 ] || return 0
  disable_mouse
  local cat key idx=0 frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' n=${#CATEGORY_KEYS[@]}
  for cat in "${CATEGORY_KEYS[@]}"; do
    idx=$((idx + 1))
    [ -t 1 ] && printf "\r${CYAN}%s${NC} scanning installed tools… ${DIM}[%d/%d]${NC} %-28.28s" \
      "${frames:$((idx % ${#frames})):1}" "$idx" "$n" "${CATEGORY_LABEL[$cat]}"
    for key in ${CATEGORY_TOOLS[$cat]}; do
      tool_is_installed "$key" && TOOL_STATE[$key]=1 || TOOL_STATE[$key]=0
    done
  done
  [ -t 1 ] && printf "\r%*s\r" 72 ''
  recount_from_state
  SCAN_DIRTY=0
}

_health() { command -v "$1" >/dev/null 2>&1 && echo "ok" || echo "--"; }

# Modern Kali ships the deb822 /etc/apt/sources.list.d/kali.sources; older
# installs use the classic one-line /etc/apt/sources.list. These helpers
# find whichever is in use and remember the format, so the sources fixes
# and the mirror rewrite work on both.
# Sets KALI_SRC_FILE + KALI_SRC_FMT as globals (NOT via stdout) and
# returns 0 when a Kali repo file is found. It must set globals directly
# rather than echo a path the caller captures with $(...), because a
# command substitution runs in a subshell whose variable changes never
# reach the caller.
KALI_SRC_FILE=""
KALI_SRC_FMT=""
kali_sources_file() {
  KALI_SRC_FILE=""; KALI_SRC_FMT=""
  local f
  if [ -f /etc/apt/sources.list ] && grep -qE '^[[:space:]]*deb .*kali-rolling' /etc/apt/sources.list 2>/dev/null; then
    KALI_SRC_FILE="/etc/apt/sources.list"; KALI_SRC_FMT="classic"; return 0
  fi
  for f in /etc/apt/sources.list.d/kali.sources /etc/apt/sources.list.d/*.sources; do
    [ -f "$f" ] || continue
    grep -qiE '^Suites:.*kali-rolling' "$f" 2>/dev/null && { KALI_SRC_FILE="$f"; KALI_SRC_FMT="deb822"; return 0; }
  done
  for f in /etc/apt/sources.list.d/kali.list /etc/apt/sources.list.d/*.list; do
    [ -f "$f" ] || continue
    grep -qE '^[[:space:]]*deb .*kali-rolling' "$f" 2>/dev/null && { KALI_SRC_FILE="$f"; KALI_SRC_FMT="classic"; return 0; }
  done
  return 1
}

current_mirror() {
  local m
  kali_sources_file || { echo "(unknown)"; return 0; }
  if [ "$KALI_SRC_FMT" = "deb822" ]; then
    m=$(grep -iE '^URIs:' "$KALI_SRC_FILE" | head -1 | grep -oE 'https?://[^ ]+' | head -1)
  else
    m=$(grep -E '^[[:space:]]*deb .*kali-rolling' "$KALI_SRC_FILE" | head -1 | grep -oE 'https?://[^ ]+' | head -1)
  fi
  m=$(echo "$m" | sed -E 's#https?://##; s#/kali/?$##')
  [ -z "$m" ] && m="(unknown)"
  echo "$m"
}

# dashboard <installed> <total>  — caller passes the one-pass totals so
# we don't re-scan every tool just to draw the header.
dashboard() { dashboard_plain "$@"; }

dashboard_plain() {
  local inst="${1:-0}" tot="${2:-0}" dr=""
  detect_container_status
  [ "$DRY_RUN" = true ] && dr="   [DRY RUN]"
  echo -e "${CYAN}┌$(dash_hr)┐${NC}"
  dash_row "${APP_NAME} v${VERSION}${dr}"
  echo -e "${CYAN}├$(dash_hr)┤${NC}"
  dash_kv "system"  "$(distro_check_label)"
  dash_kv "env"     "$(virt_label)${IN_CONTAINER:+ · inside $IN_CONTAINER container}"
  dash_kv "docker"  "$ENGINE_DOCKER"
  dash_kv "podman"  "$ENGINE_PODMAN"
  [ "$DISTRO_ID" = "kali" ] && dash_kv "mirror" "$(current_mirror)"
  dash_kv "health"  "go:$(_health go) pipx:$(_health pipx) nxc:$(_health nxc) bh:$(_health bloodhound)"
  dash_kv "tools"   "${inst}/${tot}  $(progress_bar "$inst" "$tot" 20)"
  echo -e "${CYAN}└$(dash_hr)┘${NC}"
}

# ── doctor / status — full environment report ─────────────────
cmd_doctor() {
  banner
  detect_container_status
  local rows=() ok=ok bad=bad
  _r() { rows+=("$1${_US}$2${_US}$3"); }
  if [ "$DISTRO_SUPPORTED" = true ]; then _r ok "Distro" "$(distro_label)"
  else _r bad "Distro" "$DISTRO_NAME — neither Kali nor Parrot"; fi
  _r ok "Platform" "$(virt_label)"
  if is_bare_metal; then
    _r info "Hardware" "$(hw_summary)"
    [ "$HW_SB" = on ] && _r warn "Secure Boot" "on — NVIDIA/Wi-Fi DKMS drivers need a signed module (MOK enrollment)"
    [ -z "$HW_CHASSIS" ] && _r info "Chassis" "not reported by firmware"
  fi
  _r ok "Kernel" "$(uname -r)"
  case "$ARCH_DEB" in
    amd64) _r ok "CPU arch" "x86_64 (amd64) — all tools supported" ;;
    arm64) _r warn "CPU arch" "arm64 — apt tools work; prebuilt-binary tools are chosen per arch, a few are skipped (GoPhish, Nessus, …)" ;;
    *)     _r warn "CPU arch" "$ARCH_DEB — untested; many prebuilt tools will be skipped" ;;
  esac
  _r ok "$APP_NAME" "v${VERSION}"
  if [ "$ENGINE_DOCKER" = "not installed" ]; then _r bad "Docker" "not installed  (./${APP_CMD} container docker)"; else _r ok "Docker" "$ENGINE_DOCKER"; fi
  if [ "$ENGINE_PODMAN" = "not installed" ]; then _r bad "Podman" "not installed  (./${APP_CMD} container podman)"; else _r ok "Podman" "$ENGINE_PODMAN"; fi
  [ -n "$IN_CONTAINER" ] && _r warn "Container" "$APP_NAME is running inside a $IN_CONTAINER container"
  local iv_s iv_l; iv_s="$(imp_ver_stable)"; iv_l="$(imp_ver_latest)"
  [ -n "$iv_s" ] && _r ok "Impacket" "stable v${iv_s}  (impacket-*)" || _r bad "Impacket" "stable not installed"
  [ -n "$iv_l" ] && _r ok "Impacket" "latest v${iv_l}  (*.py)" || _r bad "Impacket" "latest not installed"
  if rust_installed; then _r ok "Rust" "rustc $(rust_ver) (rustup)$(rust_has_win && echo " + Windows target")"
  elif command -v rustc >/dev/null 2>&1; then _r info "Rust" "apt rustc $(rustc --version | awk '{print $2}') — no rustup"
  else _r info "Rust" "not installed  (./${APP_CMD} toolchain rust)"; fi
  if [ -n "$(nim_ver)" ]; then _r ok "Nim" "$(nim_ver)"; else _r info "Nim" "not installed  (./${APP_CMD} toolchain nim)"; fi
  if command -v pipx >/dev/null 2>&1; then
    local _b; _b="$(pipx_broken | grep -c .)"
    [ "${_b:-0}" -gt 0 ] && _r warn "pipx" "${_b} app(s) broken by a Python upgrade  (./${APP_CMD} toolchain pipx repair)"
  fi
  [ -n "$(shell_block_state)" ] || _r info "Shell PATH" "no RedForge PATH block yet  (./${APP_CMD} toolchain shell)"
  if [ -r "$HOME/.zsh_history" ]; then
    if _hist_loads "$HOME/.zsh_history"; then _r ok "zsh history" "$(wc -l < "$HOME/.zsh_history") lines, loads cleanly"
    else _r bad "zsh history" "corrupt  (./${APP_CMD} fix history)"; fi
  fi
  local t
  for t in git curl wget go pipx python3 sudo; do
    if [ -n "$(type -P "$t")" ]; then _r ok "$t" "$(type -P "$t")"; else _r bad "$t" "missing"; fi
  done
  [ "$(pending_count)" -gt 0 ] && _r warn "Unfinished" "$(pending_count) tool(s) didn't get installed  (./${APP_CMD} retry-failed)"
  echo -e "${BOLD}Environment check${NC}\n"
  local r kind label detail m
  for r in "${rows[@]}"; do
    IFS="$_US" read -r kind label detail <<<"$r"
    case "$kind" in ok) m="${GREEN}✔${NC}" ;; warn) m="${YELLOW}▲${NC}" ;; info) m="${DIM}•${NC}" ;; *) m="${RED}✖${NC}" ;; esac
    printf '  %b %-12s %s\n' "$m" "$label" "$detail"
  done
  echo ""
}

# ── search — find a tool by name/description across all categories ──
cmd_search() {
  pipx_cache_load
  local q="${*:-}" cat key n=0
  if [ -z "$q" ]; then error "Usage: ./${APP_CMD} search <term>"; return 1; fi
  for cat in "${CATEGORY_KEYS[@]}"; do
    for key in ${CATEGORY_TOOLS[$cat]}; do
      if [[ "${key,,} ${TOOL_NAME[$key],,} ${TOOL_DESC[$key],,}" == *"${q,,}"* ]]; then
        printf "  ${GREEN}%-26s${NC} $(tool_status_badge "$key") ${DIM}[%s]${NC}\n" "${TOOL_NAME[$key]}" "$cat"
        echo -e "      ${DIM}${TOOL_DESC[$key]}${NC}"
        n=$((n+1))
      fi
    done
  done
  [ "$n" -eq 0 ] && { warn "No tools match '$q'."; return 1; }
  echo -e "\n${DIM}${n} match(es). Install with: ./${APP_CMD} install <tool>${NC}"
}

# Interactive search from the main menu: find, then offer to install.
menu_search() {
  pipx_cache_load
  local q="$1" cat key i=0 found=()
  [ -z "$q" ] && { read -rp "$(echo -e "${CYAN}?${NC} Search for: ")" q; }
  [ -z "$q" ] && return 0
  for cat in "${CATEGORY_KEYS[@]}"; do
    for key in ${CATEGORY_TOOLS[$cat]}; do
      if [[ "${key,,} ${TOOL_NAME[$key],,} ${TOOL_DESC[$key],,}" == *"${q,,}"* ]]; then
        found+=("$key"); i=$((i+1))
        printf "  ${GREEN}%2d)${NC} %-24s $(tool_status_badge "$key") ${DIM}[%s]${NC}\n" "$i" "${TOOL_NAME[$key]}" "$cat"
      fi
    done
  done
  [ "$i" -eq 0 ] && { warn "No tools match '$q'."; return 0; }
  echo ""
  read -rp "$(echo -e "${CYAN}?${NC} Install which? [1-$i, Enter to cancel]: ")" pick
  if [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le "$i" ]; then
    install_tool "${found[$((pick-1))]}"
  fi
}

# ── apt maintenance ───────────────────────────────────────────
sys_apt_update()     { ensure_sudo; dry_or_run "apt update"               sudo apt-get -y update; }
sys_apt_upgrade()    { ensure_sudo; dry_or_run "apt upgrade"              sudo apt-get -y upgrade; }
sys_apt_autoremove() { ensure_sudo; dry_or_run "apt autoremove"           sudo apt-get -y autoremove; }
sys_apt_fixbroken()  { ensure_sudo; dry_or_run "apt --fix-broken install" sudo apt-get -y --fix-broken install; }

# Install each package only if missing (keeps the log quiet and the
# summary honest), using the same repo-availability-aware apt_install.
sys_apt_ensure() {
  local p
  for p in "$@"; do
    is_installed_apt "$p" && { skip "$p"; continue; }
    # Package names differ between Kali and Parrot repos — don't fail the whole run over one.
    if [ "$DRY_RUN" != true ] && ! apt_available "$p"; then skipn "$p (not in this distro's apt repos)"; continue; fi
    apt_install "$p"
  done
}

# ── individual Kali/Parrot fixes ──
sys_fix_rockyou() {
  [ -f /usr/share/wordlists/rockyou.txt.gz ] || { skip "rockyou (already decompressed or absent)"; return 0; }
  dry_or_run "Decompressing rockyou.txt" sudo gzip -df /usr/share/wordlists/rockyou.txt.gz
}

# Make `go install` / pipx / cargo / nimble binaries reachable in new shells:
# one managed block in ~/.zshrc and ~/.bashrc (see shell_paths_install).
go_path_to_zshrc() { shell_paths_install quiet; }
sys_go_pipx_path() { shell_paths_install; }

sys_fix_sources() {
  local f
  kali_sources_file || { skipn "apt sources fix (no Kali repo file — $(distro_label) manages its own sources)"; return 0; }
  f="$KALI_SRC_FILE"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would enable deb-src + ensure non-free-firmware in $f (${KALI_SRC_FMT}, with a backup)"
    return 0
  fi
  sudo cp -n "$f" "${f}.redforge.bak"
  if [ "$KALI_SRC_FMT" = "deb822" ]; then
    grep -qiE '^Types:.*deb-src' "$f" || sudo sed -i -E 's/^(Types:[[:space:]].*\bdeb)([[:space:]]*)$/\1 deb-src/I' "$f"
    grep -qiE '^Components:.*non-free-firmware' "$f" || sudo sed -i -E 's/^(Components:.*)$/\1 non-free-firmware/I' "$f"
  else
    sudo sed -i -E 's/^#\s*(deb-src https?:\/\/[^ ]+ kali-rolling.*)/\1/' "$f"
    sudo sed -i -E '/kali-rolling/ { /non-free-firmware/! s/non-free([[:space:]]|$)/non-free non-free-firmware\1/ }' "$f"
  fi
  info "Repo fixed in $f (deb-src + non-free-firmware). Backup: ${f}.redforge.bak"
}

# _etc_backup <file> — keep ONE pristine copy next to the file the first time redforge edits it
_etc_backup() { [ -f "$1" ] && [ ! -e "$1.redforge.bak" ] && sudo cp -p "$1" "$1.redforge.bak"; return 0; }

sys_fix_smbconf() {
  local f=/etc/samba/smb.conf
  [ -f "$f" ] || { skip "smb.conf (not present)"; return 0; }
  grep -qi 'client min protocol = LANMAN1' "$f" && { skip "smb.conf LANMAN1 (already set)"; return 0; }
  if is_bare_metal && [ -z "${RF_OPTIN:-}" ]; then
    # Lowers the SMB *client* floor to SMBv1 for every share this machine ever connects to.
    warn "Bare metal: this lets smbclient/mount.cifs fall back to SMBv1 (LANMAN1) for ALL servers, not just lab targets."
    _ask_yn "Allow SMBv1 client connections on this physical machine?" n || { skipn "smb.conf LANMAN1 (bare metal — left at the safe default; opt in with './${APP_CMD} fix smb')"; return 0; }
  fi
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would set 'client min protocol = LANMAN1' in $f"
    return 0
  fi
  _etc_backup "$f"
  if grep -qiE '^\s*client min protocol' "$f"; then
    sudo sed -i -E 's/^\s*client min protocol =.*/   client min protocol = LANMAN1/I' "$f"
  else
    sudo sed -i '/^\[global\]/a\   client min protocol = LANMAN1' "$f"
  fi
  info "smb.conf: client min protocol = LANMAN1 (lets smbclient talk to legacy SMBv1 hosts). Original saved as ${f}.redforge.bak"
}

sys_fix_binfmt() {
  # Modern systemd mounts binfmt_misc on demand; only act when it genuinely isn't available.
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would make sure binfmt_misc is mounted (skipped when it already is; /etc/fstab is only edited on a VM, with a backup)"
    return 0
  fi
  if [ -e /proc/sys/fs/binfmt_misc/status ]; then skip "binfmt_misc (already mounted)"; return 0; fi
  grep -qi binfmt_misc < <(lsmod) || sudo modprobe binfmt_misc 2>/dev/null || true
  grep -qi binfmt_misc < <(mount) || sudo mount binfmt_misc 2>/dev/null || true
  if is_bare_metal; then
    info "binfmt_misc mounted for this boot (/etc/fstab left untouched on bare metal)."
    return 0
  fi
  if ! grep -qi binfmt_misc /etc/fstab; then
    _etc_backup /etc/fstab
    echo 'binfmt_misc /proc/sys/fs/binfmt_misc binfmt_misc defaults 0 0' | sudo tee -a /etc/fstab >/dev/null
  fi
  info "binfmt_misc loaded, mounted, and persisted in /etc/fstab (backup: /etc/fstab.redforge.bak)."
}

# ── VM guest tools (reuses the optimize-category installer) ────
sys_vm_guest_tools() { sys_platform_setup; }

# ── Distro helpers for the new-VM flow ────────────────────────
is_kali()   { [ "$DISTRO_ID" = "kali" ]; }
is_parrot() { [ "$DISTRO_ID" = "parrot" ]; }
# skipn "<what>" — like skip(), for steps that simply don't apply
skipn() { echo -e "  ${DIM}○ $1 — skipping${NC}"; }
# kali_only "<what>" — returns 1 (and says so) when not on Kali
kali_only() { is_kali && return 0; skipn "$1 (Kali-only — not needed on $(distro_label))"; return 1; }

# Download a URL to a temp file; echo the path (empty + rc 1 on failure).
_fetch_tmp() {
  local t; t="$(mktemp)" || return 1
  if rf_dl "$1" "$t" && [ -s "$t" ]; then echo "$t"; else rm -f "$t"; return 1; fi
}

# Kali archive signing key. Instead
# of a pinned sha1 (goes stale on every key rotation) the downloaded
# keyring is verified by the signing-key FINGERPRINT before install.
sys_kali_signingkey() {
  kali_only "Kali signing key" || return 0
  local fpr="827C8569F2518CC677FECA1AED65462EC8D5E4C5" dest=/usr/share/keyrings/kali-archive-keyring.gpg
  if grep -qi "$fpr" < <(gpg --show-keys --with-colons "$dest" 2>/dev/null); then
    skip "Kali signing key"; return 0
  fi
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would download archive.kali.org/archive-keyring.gpg, verify fingerprint ${fpr:0:16}…, install to $dest"
    return 0
  fi
  local t; t="$(_fetch_tmp https://archive.kali.org/archive-keyring.gpg)" || { error "Couldn't download the Kali keyring."; return 1; }
  if grep -qi "$fpr" < <(gpg --show-keys --with-colons "$t" 2>/dev/null); then
    sudo install -m 644 "$t" "$dest" && info "Kali signing key installed."
    sys_apt_update
  else
    error "Downloaded keyring does NOT contain the expected signing key — not installing."
  fi
  rm -f "$t"
}

sys_fix_hushlogin() {
  [ -f "$HOME/.hushlogin" ] && { skip ".hushlogin"; return 0; }
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would create ~/.hushlogin"; return 0; fi
  touch "$HOME/.hushlogin" && info "Created ~/.hushlogin (quiet SSH/login banner)."
}

# Lets root-run GUI apps (e.g. sudo burpsuite/wireshark) open on your display.
sys_fix_xhost_root() {
  command -v xhost >/dev/null 2>&1 || { skipn "xhost (not installed)"; return 0; }
  [ -n "${DISPLAY:-}" ] || { skipn "xhost root access (no graphical session)"; return 0; }
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would run: xhost +SI:localuser:root"; return 0; fi
  xhost +SI:localuser:root >/dev/null 2>&1 && info "root allowed on your X display (xhost)."
}

sys_fix_grub() {
  [ -f /etc/default/grub ] || { skipn "grub (/etc/default/grub not found)"; return 0; }
  grep -q 'mitigations=off' /etc/default/grub 2>/dev/null && { skip "grub mitigations=off (already set)"; return 0; }
  { [ -x /usr/sbin/update-grub ] || command -v update-grub >/dev/null 2>&1; } || { warn "update-grub not found — skipping grub tweak."; return 0; }
  if is_bare_metal && [ -z "${RF_OPTIN:-}" ]; then
    # On real hardware this switches off the Spectre/Meltdown-class CPU
    # protections — fine on a throwaway lab VM, a real risk on a physical machine.
    warn "Bare metal: mitigations=off would disable CPU vulnerability protections (Spectre/Meltdown) on this physical machine."
    _ask_yn "Apply mitigations=off anyway?" n || { skipn "grub mitigations=off (bare metal — left at the safe default; opt in with './${APP_CMD} fix grub')"; return 0; }
  fi
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would append mitigations=off to GRUB_CMDLINE_LINUX_DEFAULT and run update-grub"
    return 0
  fi
  # Works for any existing value ("quiet", "quiet splash", …), not just "quiet".
  sudo sed -i -E '/^GRUB_CMDLINE_LINUX_DEFAULT=/ s/"$/ mitigations=off"/' /etc/default/grub
  dry_or_run "update-grub" sudo update-grub
  warn "grub: mitigations=off added — reboot for it to take effect (trades CPU-vuln mitigations for speed)."
}

sys_remove_kali_undercover() {
  kali_only "kali-undercover removal" || return 0
  is_installed_apt kali-undercover || { skipn "kali-undercover (not installed)"; return 0; }
  dry_or_run "Removing kali-undercover" sudo apt-get remove -y -qq kali-undercover
}

sys_fix_lightdm_theme() {
  kali_only "LightDM dark theme" || return 0
  local f=/etc/lightdm/lightdm-gtk-greeter.conf
  [ -f "$f" ] && grep -q 'Kali-Light' "$f" || { skip "LightDM theme (already dark / not present)"; return 0; }
  dry_or_run "Setting LightDM greeter theme to Kali-Dark" sudo sed -i 's/Kali-Light/Kali-Dark/g' "$f"
}

# Wide-compat client SSH config (lets ssh talk to old devices). Ships
# with kali-defaults only. Note it re-enables legacy algorithms.
sys_fix_ssh_widecompat() {
  local src=/usr/share/kali-defaults/etc/ssh/ssh_config.d/kali-wide-compat.conf
  [ -f "$src" ] || { skipn "SSH wide-compat (kali-defaults file not present on $(distro_label))"; return 0; }
  [ -f /etc/ssh/ssh_config.d/kali-wide-compat.conf ] && { skip "SSH wide-compat"; return 0; }
  if is_bare_metal && [ -z "${RF_OPTIN:-}" ]; then
    warn "Bare metal: this re-enables legacy/weak SSH algorithms for every ssh connection this machine makes."
    _ask_yn "Install the SSH wide-compat client config on this physical machine?" n || { skipn "SSH wide-compat (bare metal — left at the safe default)"; return 0; }
  fi
  # Client-side config only — it takes effect on the next ssh connection; the ssh server is not touched.
  dry_or_run "Installing SSH wide-compat config" sudo cp -f "$src" /etc/ssh/ssh_config.d/kali-wide-compat.conf
}

# Replace nmap's broken clamav-exec.nse / http-shellshock.nse with the
# upstream nmap versions (downloaded first, swapped only on success).
_nse_update() {
  local f="$1" t
  t="$(_fetch_tmp "https://raw.githubusercontent.com/nmap/nmap/master/scripts/$f")" || return 1
  sudo install -m 644 "$t" "/usr/share/nmap/scripts/$f"; local rc=$?
  rm -f "$t"; return $rc
}
sys_fix_nmap_scripts() {
  [ -d /usr/share/nmap/scripts ] || { skipn "nmap scripts (nmap not installed)"; return 0; }
  local f
  for f in clamav-exec.nse http-shellshock.nse; do
    dry_or_run "Updating nmap script $f" _nse_update "$f"
  done
  dry_or_run "Rebuilding nmap script db" sudo nmap --script-updatedb
}

# ── Container engine installer (Docker or Podman) ─────────────
# Works on Kali and Parrot. Parrot usually ships Podman already; Kali
# ships neither. Shows what's present, lets you pick, installs the
# engine + a compose tool, and re-runs detection so the dashboard and
# doctor reflect the result immediately.
_engine_have_real_docker() { command -v docker >/dev/null 2>&1 && [ "$DOCKER_IS_SHIM" != true ]; }

_compose_pkg_install() {   # docker compose package, first one this distro has
  local p
  for p in docker-compose-v2 docker-compose-plugin docker-compose; do
    is_installed_apt "$p" && { skip "$p"; return 0; }
  done
  for p in docker-compose-v2 docker-compose-plugin docker-compose; do
    apt_available "$p" && { apt_install "$p"; return 0; }
  done
  warn "No docker compose package in this distro's repos."
}

_install_docker_engine() {
  if [ "$DOCKER_IS_SHIM" = true ]; then
    warn "'docker' is currently the podman-docker shim — docker.io conflicts with it."
    if [ -t 0 ] && [ "$ASSUME_YES" != true ]; then
      read -rp "$(echo -e "${CYAN}?${NC} Remove podman-docker and install real Docker? [y/N]: ")" a
      [[ "$a" =~ ^[Yy]$ ]] || { warn "Cancelled — nothing changed."; return 1; }
      dry_or_run "Removing podman-docker shim" sudo apt-get remove -y -qq podman-docker || return 1
    else
      warn "Non-interactive run — not replacing the shim. Re-run './${APP_CMD} container docker' interactively."
      return 1
    fi
  fi
  is_installed_apt docker.io && skip "docker.io" || apt_install docker.io || return 1
  _compose_pkg_install
  dry_or_run "Enabling Docker service" sudo systemctl enable --now docker
  if ! grep -qx docker < <(id -nG | tr ' ' '\n'); then
    dry_or_run "Adding $(whoami) to the docker group" sudo usermod -aG docker "$(whoami)"
    warn "Log out/in for the docker group to apply. Note: docker-group members are effectively root on this machine."
  fi
}

_install_podman_engine() {
  is_installed_apt podman && skip "podman" || apt_install podman || return 1
  sys_apt_ensure uidmap
  is_installed_apt podman-compose && skip "podman-compose" || apt_install podman-compose
  if ! _engine_have_real_docker && [ "$DOCKER_IS_SHIM" != true ] && [ -t 0 ] && [ "$ASSUME_YES" != true ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Also install the 'docker' command alias (podman-docker) so docker CLI commands run Podman? [y/N]: ")" a
    [[ "$a" =~ ^[Yy]$ ]] && apt_install podman-docker
  fi
}

# sys_install_container_engine [docker|podman]
sys_install_container_engine() {
  local want="${1:-}" def="docker" c
  ensure_sudo
  detect_container_status
  step "Container engines — docker: ${ENGINE_DOCKER} | podman: ${ENGINE_PODMAN}"
  command -v podman >/dev/null 2>&1 && def="podman"
  if [ -z "$want" ]; then
    if [ -t 0 ] && [ "$ASSUME_YES" != true ]; then
      echo -e "\n  ${GREEN}1)${NC} Podman  ${DIM}— rootless, no daemon, no root-equivalent group${NC}"
      echo -e "  ${GREEN}2)${NC} Docker  ${DIM}— most tutorials/compose files assume it${NC}"
      echo -e "  ${GREEN}3)${NC} Both"
      echo -e "  ${YELLOW}Q)${NC} Cancel\n"
      read -rp "$(echo -e "${CYAN}?${NC} Install which? [default: ${def}]: ")" c
      case "${c,,}" in
        1|podman) want=podman ;; 2|docker) want=docker ;; 3|both) want=both ;;
        q) warn "Cancelled."; return 0 ;; "") want="$def" ;;
        *) warn "Invalid choice."; return 1 ;;
      esac
    else
      want="$def"; info "Non-interactive — defaulting to $want."
    fi
  fi
  case "$want" in
    docker) _install_docker_engine ;;
    podman) _install_podman_engine ;;
    both)   _install_podman_engine; _install_docker_engine ;;
    *) error "Usage: ./${APP_CMD} container [docker|podman|both]"; return 1 ;;
  esac
  local rc=$?
  [ "$DRY_RUN" = true ] || { detect_containers; detect_container_status; }
  info "Now: docker: ${ENGINE_DOCKER} | podman: ${ENGINE_PODMAN}"
  return $rc
}

# New-VM step: make sure an engine + compose exist (installs one if none).
sys_fix_docker_compose() {
  if ! command -v docker >/dev/null 2>&1 && ! command -v podman >/dev/null 2>&1; then
    info "No container engine found."
    sys_install_container_engine
    return 0
  fi
  if [ "$DOCKER_IS_SHIM" = true ] || { command -v podman >/dev/null 2>&1 && ! _engine_have_real_docker; }; then
    info "Podman-based setup detected — making sure podman-compose is present."
    is_installed_apt podman-compose && skip "podman-compose" || apt_install podman-compose
  else
    _compose_pkg_install
  fi
}

_chrome_install() {
  local t; t="$(_fetch_tmp https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb)" || return 1
  sudo apt-get install -y -qq "$t"; local rc=$?
  rm -f "$t"; return $rc
}
sys_install_chrome() {
  command -v google-chrome >/dev/null 2>&1 && { skip "Google Chrome"; return 0; }
  [ "$(dpkg --print-architecture)" = "amd64" ] || { skipn "Google Chrome (only published for amd64)"; return 0; }
  dry_or_run "Installing Google Chrome (gowitness dependency)" _chrome_install
}

_ghidra_install() {
  local url t d=/opt/ghidra
  url="$(rf_gh_asset NationalSecurityAgency/ghidra '\.zip')"
  [ -n "$url" ] || { echo "couldn't resolve latest Ghidra release"; return 1; }
  t="$(mktemp -d)" || return 1
  rf_dl "$url" "$t/ghidra.zip" && unzip -qq -o "$t/ghidra.zip" -d "$t" || { rm -rf "$t"; return 1; }
  sudo rm -rf "$d"; sudo mkdir -p "$d"
  sudo mv "$t"/ghidra_*/* "$d"/
  sudo ln -sf "$d/ghidraRun" /usr/local/bin/ghidra
  printf '[Desktop Entry]\nVersion=1.0\nName=Ghidra\nComment=Open-source reverse engineering tool\nExec=%s/ghidraRun\nIcon=%s/docs/images/GHIDRA_1.png\nTerminal=false\nType=Application\nCategories=Development;ReverseEngineering;\n' "$d" "$d" \
    | sudo tee /usr/share/applications/ghidra.desktop >/dev/null
  rm -rf "$t"
}
sys_install_ghidra() {
  [ -x /opt/ghidra/ghidraRun ] && { skip "Ghidra"; return 0; }
  local p
  for p in openjdk-25-jdk openjdk-23-jdk openjdk-21-jdk default-jdk; do
    is_installed_apt "$p" && break
    apt_available "$p" && { apt_install "$p"; break; }
  done
  sys_apt_ensure unzip
  dry_or_run "Installing latest Ghidra to /opt/ghidra" _ghidra_install
}

_wayback_install() {
  local t; t="$(_fetch_tmp https://github.com/Neolex-Security/WaybackRust/releases/download/v0.2.12/waybackrust-x86_64-unknown-linux-gnu.tar.gz)" || return 1
  sudo tar xzf "$t" -C /usr/local/bin waybackrust 2>/dev/null || sudo tar xzf "$t" -C /usr/local/bin
  local rc=$?; rm -f "$t"
  sudo chmod +x /usr/local/bin/waybackrust 2>/dev/null; return $rc
}
sys_install_waybackrust() {
  command -v waybackrust >/dev/null 2>&1 && { skip "waybackrust"; return 0; }
  [ "$(uname -m)" = "x86_64" ] || { skipn "waybackrust (prebuilt binary is x86_64 only)"; return 0; }
  dry_or_run "Installing waybackrust" _wayback_install
}

_vscode_install() {
  sudo apt-get install -y -qq wget gpg apt-transport-https || return 1
  rf_apt_key https://packages.microsoft.com/keys/microsoft.asc /etc/apt/keyrings/packages.microsoft.gpg dearmor || return 1
  echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" \
    | sudo tee /etc/apt/sources.list.d/vscode.list >/dev/null
  sudo apt-get update -qq && sudo apt-get install -y -qq code
}
sys_install_vscode() {
  command -v code >/dev/null 2>&1 && { skip "VS Code"; return 0; }
  dry_or_run "Installing Microsoft VS Code (adds Microsoft apt repo)" _vscode_install
}

# spike 2.9: current Kali builds are broken, so we pin the old
# deb and holds it. Kali only (the deb is hosted on old.kali.org).
_spike_install() {
  local arch t; arch="$(dpkg --print-architecture)"
  t="$(_fetch_tmp "https://old.kali.org/kali/pool/main/s/spike/spike_2.9-1kali6_${arch}.deb")" || return 1
  sudo apt-mark unhold spike >/dev/null 2>&1
  sudo apt-get install -y -qq "$t" && sudo apt-mark hold spike >/dev/null 2>&1
  local rc=$?; rm -f "$t"; return $rc
}
sys_fix_spike() {
  kali_only "spike 2.9 pin" || return 0
  grep -q '^Version: 2.9-1kali6' < <(dpkg -s spike 2>/dev/null) && { skip "spike 2.9"; return 0; }
  dry_or_run "Installing spike 2.9 (pinned + held)" _spike_install
}

# apt package if the distro ships it, otherwise 'go install' fallback.
# sys_apt_or_go <bin> <apt-pkg> <go-module>
sys_apt_or_go() {
  local bin="$1" pkg="$2" mod="$3"
  command -v "$bin" >/dev/null 2>&1 && { skip "$bin"; return 0; }
  if apt_available "$pkg"; then apt_install "$pkg"
  elif command -v go >/dev/null 2>&1; then dry_or_run "go install $bin" go install "$(rf_go_spec "$mod")"
  else warn "$bin: not in apt and Go isn't installed."; fi
}

# Tools that fix-missing installs and the catalog already has
# installers for — reuse them (skips cleanly when already installed).
NEWVM_TOOLS="impacket_stable impacket netexec peass_ng chisel proxychains_ng amass sqlmap hydra wfuzz ffuf gobuster enum4linux_ng theharvester plumhound remmina xfreerdp3 masscan naabu"
sys_newvm_tools() {
  local k
  # shellcheck disable=SC2086
  pending_add $NEWVM_TOOLS
  for k in $NEWVM_TOOLS; do
    [ -n "${TOOL_NAME[$k]:-}" ] || continue
    install_tool "$k"
  done
}

# ── Personal toolset — your own pick, installed on every new VM ──
# Edit this list to add/remove what `newvm` brings along for you.
DEFAULT_MY_TOOLSET="ligolo_ng rubeus mimikatz php_reverse_shell pkinit_tools pywhisker \
targeted_kerberoast sliver lazagne sysinternals certify updog adidnsdump soapy \
adwsdomaindump bofhound inveigh domain_password_spray trevorspray smb_killer udpz \
rusthound penelope rlwrap pre2k bloodhound bloodhound_ctl \
bloodyad naabu nuclei httpx katana feroxbuster dirsearch bloodbash"
MY_TOOLSET="$DEFAULT_MY_TOOLSET"   # replaced by ~/.config/redforge/toolset.conf when you save one (load_my_toolset)
sys_my_toolset() {
  local k
  step "Personal toolset"
  # shellcheck disable=SC2086
  pending_add $MY_TOOLSET
  for k in $MY_TOOLSET; do
    if [ -z "${TOOL_NAME[$k]:-}" ]; then
      warn "MY_TOOLSET: unknown tool key '$k' — skipping."
      continue
    fi
    install_tool "$k"
  done
}

# Which category a tool key lives under — MY_TOOLSET doesn't track this
# itself, so look it up from CATEGORY_TOOLS for display purposes only.
_toolset_category_of() {
  local k="$1" cat
  for cat in "${CATEGORY_KEYS[@]}"; do
    [[ " ${CATEGORY_TOOLS[$cat]} " == *" $k "* ]] && { echo "$cat"; return 0; }
  done
  return 1
}

# Lists what `my-toolset` / `newvm`'s personal-toolset step would install,
# with live install status — doesn't install anything.
sys_my_toolset_list() {
  pipx_cache_load
  banner
  local k cat n=0
  for k in $MY_TOOLSET; do
    if [ -z "${TOOL_NAME[$k]:-}" ]; then
      warn "MY_TOOLSET: unknown tool key '$k'"
      continue
    fi
    cat="$(_toolset_category_of "$k")"
    printf "  ${GREEN}%-26s${NC} $(tool_status_badge "$k") ${DIM}[%s]${NC}\n" "${TOOL_NAME[$k]}" "${cat:-?}"
    echo -e "      ${DIM}${TOOL_DESC[$k]}${NC}"
    n=$((n+1))
  done
  echo -e "\n${DIM}${n} tool(s) in your personal toolset (change it with: ./${APP_CMD} my-toolset edit). Install with: ./${APP_CMD} my-toolset${NC}"
}

# ── the "fix missing" bundle ──
sys_fix_missing() {
  ensure_sudo
  step "Fix missing — full system setup on $(distro_label) (this can take a while)"
  apt_wait_lock
  sys_kali_signingkey
  sys_apt_update
  sys_fix_sources
  sys_fix_hushlogin
  sys_fix_xhost_root
  sys_fix_grub
  sys_fix_smbconf
  sys_fix_binfmt
  sys_remove_kali_undercover
  sys_fix_lightdm_theme
  step "Base build/dev packages"
  sys_apt_ensure build-essential dkms "linux-headers-$(uname -r)" golang-go pipx \
                 python3-venv python3-pip python3-setuptools python3-dev libssl-dev net-tools \
                 dnsutils jq git curl wget unzip virt-what cifs-utils dbus-x11 seclists wordlists \
                 autogen automake libu2f-udev libwacom-common libguestfs-tools nmap
  step "Everyday tools"
  sys_apt_ensure gedit htop locate flameshot sshuttle neo4j set gcc-mingw-w64-x86-64-win32 \
                 python3-pyftpdlib python3-future enum4linux
  info "Skipping Python 2 / pip2 modules — Python 2 is end-of-life and no longer packaged."
  sys_fix_rockyou
  sys_go_pipx_path
  install_silence_pcbeep
  install_disable_power_mgmt
  sys_fix_nmap_scripts
  sys_fix_ssh_widecompat
  step "Containers"
  sys_fix_docker_compose
  step "Pentest tooling"
  sys_install_chrome
  sys_apt_or_go gowitness gowitness github.com/sensepost/gowitness
  sys_apt_or_go httprobe httprobe github.com/tomnomnom/httprobe
  sys_apt_or_go assetfinder assetfinder github.com/tomnomnom/assetfinder
  sys_install_waybackrust
  sys_fix_spike
  sys_newvm_tools
  sys_install_ghidra
  sys_install_vscode
  step "Platform setup ($(virt_label))"
  sys_platform_setup
  sys_apt_autoremove
  sys_apt_fixbroken
  info "Fix missing complete."
}

# ── opt-in root login (OFF by default, interactive-only) ──────
sys_enable_root_login() {
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would prompt (interactive-only) to enable root login"
    return 0
  fi
  if [ ! -t 0 ]; then
    warn "Enable-root-login is interactive-only — skipping (no TTY)."
    return 0
  fi
  echo -e "\n${RED}╭─ ENABLE ROOT LOGIN — READ CAREFULLY ──────────────────────╮${NC}"
  echo -e "  Kali defaults to a normal user. This installs ${YELLOW}kali-root-login${NC}"
  echo -e "  and sets a ${RED}root password${NC} so you can log in directly as root."
  echo -e "  Only do this on a disposable lab VM. ${RED}It is OFF by default.${NC}"
  echo -e "${RED}╰───────────────────────────────────────────────────────────╯${NC}"
  read -rp "$(echo -e "${CYAN}?${NC} Type exactly ${YELLOW}ENABLE${NC} to proceed (anything else cancels): ")" ans
  [ "$ans" = "ENABLE" ] || { warn "Root login not enabled."; return 0; }
  ensure_sudo
  is_installed_apt kali-root-login && skip "kali-root-login" || apt_install kali-root-login "Kali-only package"
  info "Now set a password for the root account:"
  sudo passwd root
  info "Root login enabled."
}

# ── New VM / system setup ───────────
sys_new_vm_setup() {
  if [ "$DRY_RUN" != true ] && [ -t 0 ] && [ "$ASSUME_YES" != true ]; then
    echo -e "\n${CYAN}New VM Setup${NC} (first-run setup for $(distro_label)) runs:"
    echo -e "  ${DIM}signing key (Kali) → apt update → sources/grub/smb/binfmt/ssh fixes → dev packages${NC}"
    echo -e "  ${DIM}→ rockyou, go/pipx, nmap NSE fixes → docker/podman compose → chrome, ghidra, vscode,${NC}"
    echo -e "  ${DIM}  gowitness, netexec, remmina/xfreerdp3, masscan/naabu & other tools → your personal toolset → VM guest tools / bare-metal hardware setup → autoremove → fix-broken${NC}"
    echo -e "  ${DIM}→ wallpaper + login background (you're asked next — say no to skip it)${NC}"
    if is_bare_metal; then
      echo -e "  ${YELLOW}Bare metal:${NC} ${DIM}changes are limited to packages, ~/Desktop/Tools, the docker group and (Kali) the apt sources, backed up.${NC}"
      echo -e "  ${DIM}Left alone unless you opt in: grub mitigations=off, sleep/lock settings, SMBv1, legacy SSH algorithms, /etc/fstab, NVIDIA driver.${NC}"
      echo -e "  ${DIM}Consider a Timeshift snapshot first (./${APP_CMD} hardware offers to install it).${NC}"
    fi
    read -rp "$(echo -e "${CYAN}?${NC} Proceed? [y/N]: ")" c
    [[ "$c" =~ ^[Yy]$ ]] || { warn "Cancelled."; return 0; }
  fi
  # Wallpaper: asked now (so the long install can run unattended), applied at the end.
  local wp_img="" w
  wp_img="$(wp_shipped | head -1)"
  if [ -n "$wp_img" ]; then
    if [ "$DRY_RUN" = true ]; then :
    elif [ -t 0 ] && [ "$ASSUME_YES" != true ]; then
      read -rp "$(echo -e "${CYAN}?${NC} Also set the RedForge wallpaper ($(basename "${wp_img%.*}")) as your desktop + login background? [Y/n]: ")" w
      [[ "$w" =~ ^[Nn]$ ]] && wp_img=""
    else
      wp_img=""   # unattended: leave the desktop alone (run ./redforge wallpaper later)
    fi
  fi
  report_begin
  sys_fix_missing
  if [ "$DRY_RUN" = true ] || [ ! -t 0 ] || [ "$ASSUME_YES" = true ]; then
    sys_my_toolset
  else
    read -rp "$(echo -e "${CYAN}?${NC} Also install your personal toolset (${YELLOW}$(echo $MY_TOOLSET | wc -w)${NC} tools)? [Y/n]: ")" mt
    [[ "$mt" =~ ^[Nn]$ ]] || sys_my_toolset
  fi
  if [ "$DRY_RUN" != true ] && [ -t 0 ] && [ "$ASSUME_YES" != true ] && is_kali; then
    read -rp "$(echo -e "${CYAN}?${NC} Also enable root login? (off by default) [y/N]: ")" r
    [[ "$r" =~ ^[Yy]$ ]] && sys_enable_root_login
  fi
  if [ -n "$wp_img" ]; then
    cmd_wallpaper "$wp_img" || warn "Wallpaper step didn't finish — the rest of the setup is unaffected. Retry later: ./${APP_CMD} wallpaper"
  else
    note "Wallpaper skipped — set it any time: ./${APP_CMD} wallpaper (or SYSTEM & MORE → Wallpaper + login background)."
  fi
  local _rr=0
  run_report || _rr=1
  if is_bare_metal; then info "New system setup complete — a reboot is recommended (firmware/drivers)."
  else info "New VM Setup complete — a reboot is recommended (grub + guest tools)."; fi
  if [ "$(id_next_stage)" = init ]; then
    info "Next: replace the default kali/parrot user and set a hostname — ./${APP_CMD} identity"
  fi
  return $_rr
}

# ── fastest-mirror speedtest (ping, then download speed) ──
sys_mirror_speedtest() {
  ensure_sudo
  check_tool curl curl
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would fetch the Kali mirror list, ping + speed-test them, and (on confirm) rewrite /etc/apt/sources.list to the fastest"
    return 0
  fi
  step "Fetching Kali mirror list..."
  local list
  list=$(curl -s 'http://http.kali.org/README?mirrorlist' | grep -oE 'https?://[^"<> ]+/kali/' | sed 's#/kali/$##' | sort -u)
  [ -z "$list" ] && { error "Couldn't fetch the mirror list — check network/DNS."; return 1; }

  step "Ping-testing mirrors by round-trip time..."
  local pingfile; pingfile=$(mktemp)
  local m host rtt
  for m in $list; do
    host=$(echo "$m" | sed -E 's#https?://##; s#/.*##')
    rtt=$(ping -c1 -W1 "$host" 2>/dev/null | grep -oE 'time=[0-9.]+' | cut -d= -f2)
    if [ -n "$rtt" ]; then
      echo "$rtt $m" >> "$pingfile"
      printf "  ${GREEN}+${NC} %-42s ${DIM}%sms${NC}\n" "$host" "$rtt"
    fi
  done
  local best; best=$(sort -n "$pingfile" | head -5)
  rm -f "$pingfile"
  [ -z "$best" ] && { error "No mirrors responded to ping."; return 1; }

  step "Speed-testing the 5 lowest-latency mirrors..."
  local speedfile; speedfile=$(mktemp)
  local spd
  while read -r rtt m; do
    [ -z "$m" ] && continue
    spd=$(curl -s --max-time 20 -o /dev/null -w '%{speed_download}' "$m/kali/README")
    echo "${spd%.*} $m" >> "$speedfile"
    printf "  ${GREEN}+${NC} %-42s ${DIM}%s B/s${NC}\n" "$(echo "$m" | sed -E 's#https?://##')" "${spd%.*}"
  done <<< "$best"
  local winner; winner=$(sort -nr "$speedfile" | head -1 | awk '{print $2}')
  rm -f "$speedfile"
  [ -z "$winner" ] && { error "Speed test produced no result."; return 1; }

  echo -e "\n  ${GREEN}Fastest mirror:${NC} $winner"
  local f; kali_sources_file || { error "No Kali repo file found to update."; return 1; }
  f="$KALI_SRC_FILE"
  read -rp "$(echo -e "${CYAN}?${NC} Rewrite $f to use it? [y/N]: ")" c
  [[ "$c" =~ ^[Yy]$ ]] || { warn "Left $f unchanged."; return 0; }
  sudo cp "$f" "${f}.redforge.$(date +%F-%H%M%S).bak"
  if [ "$KALI_SRC_FMT" = "deb822" ]; then
    sudo sed -i -E "s#^(URIs:[[:space:]]*)https?://[^ ]+/kali/?#\1${winner}/kali/#I" "$f"
  else
    sudo sed -i -E "s#(deb(-src)? )https?://[^ ]+/kali #\1${winner}/kali #g" "$f"
  fi
  info "$f now points at $(echo "$winner" | sed -E 's#https?://##') (backup saved)."
  sys_apt_update
}

# ── system maintenance submenu ────────────────────────────────
sys_maintenance_menu() {
  if ui_interactive; then system_menu_ui; return; fi
  while true; do
    clear 2>/dev/null || true
    scan_tool_counts
    dashboard "$SCAN_INST" "$SCAN_TOTAL"
    echo -e "\n${CYAN}SYSTEM MAINTENANCE${NC}\n"
    echo -e "  ${GREEN}1)${NC} apt update"
    echo -e "  ${GREEN}2)${NC} apt upgrade"
    echo -e "  ${GREEN}3)${NC} apt autoremove"
    echo -e "  ${GREEN}4)${NC} apt --fix-broken install"
    echo -e "  ${GREEN}5)${NC} all of the above ${DIM}(update → upgrade → autoremove → fix-broken)${NC}"
    echo -e "\n  ${CYAN}Fixes${NC}"
    echo -e "  ${GREEN}6)${NC} Upgrade ${DIM}(sources + kernel headers + upgrade + guest additions)${NC}"
    echo -e "  ${GREEN}7)${NC} Reconfigure timezone     ${GREEN}8)${NC} Reconfigure keyboard"
    echo -e "  ${GREEN}9)${NC} Lin/WinPEAS → /opt       ${GREEN}0)${NC} Broken-XFCE fix"
    echo -e "  ${GREEN}S)${NC} Kali signing key         ${GREEN}V)${NC} Install VS Code"
    echo -e "  ${GREEN}H)${NC} Corrupt zsh history"
    echo -e "\n  ${YELLOW}B)${NC} Back\n"
    menu_read "${CYAN}?${NC} Choice: "
    case "$choice" in
      1) sys_apt_update; pauseenter ;;
      2) sys_apt_upgrade; pauseenter ;;
      3) sys_apt_autoremove; pauseenter ;;
      4) sys_apt_fixbroken; pauseenter ;;
      5) sys_apt_update; sys_apt_upgrade; sys_apt_autoremove; sys_apt_fixbroken; pauseenter ;;
      6) sys_fix_upgrade; pauseenter ;;
      7) sys_fix_timezone; pauseenter ;;
      8) sys_fix_keyboard; pauseenter ;;
      9) sys_install_peas_opt; pauseenter ;;
      0) sys_fix_brokenxfce; pauseenter ;;
      [Ss]) ensure_sudo; sys_kali_signingkey; pauseenter ;;
      [Vv]) ensure_sudo; sys_install_vscode; pauseenter ;;
      [Hh]) sys_fix_history; pauseenter ;;
      [Bb]|__eof__) return ;;
      '') ;;
      *) warn "Invalid choice."; sleep 1 ;;
    esac
  done
}

cat_index() {
  local i=0 c
  for c in "${CATEGORY_KEYS[@]}"; do [ "$c" = "$1" ] && { echo "$i"; return; }; i=$((i+1)); done
  echo 0
}

