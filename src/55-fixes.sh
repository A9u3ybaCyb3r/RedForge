# ═════════════════════════════════════════════════════════════════
# SYSTEM FIXES — everything the older tools
# menu offered that isn't a catalogue tool: timezone, keyboard, the
# upgrade flow, broken XFCE, PEAS in /opt, full hypervisor
# guest-additions handling. Reach them with:  ./redforge fix <item>
# or from the interactive menu: M (System maintenance).
# ═════════════════════════════════════════════════════════════════
_need_tty() { [ -t 0 ] && return 0; warn "$1 needs an interactive terminal — skipping."; return 1; }

sys_fix_timezone() {
  _need_tty "Timezone reconfigure" || return 1
  step "Reconfiguring timezone (current: $(cat /etc/timezone 2>/dev/null || echo unknown))"
  [ "$DRY_RUN" = true ] && { echo -e "${DIM}[dry-run]${NC} would run: sudo dpkg-reconfigure tzdata"; return 0; }
  ensure_sudo; sudo dpkg-reconfigure tzdata
  info "Timezone is now: $(cat /etc/timezone 2>/dev/null || echo unknown)"
}

sys_fix_keyboard() {
  _need_tty "Keyboard reconfigure" || return 1
  local cur; cur="$(grep XKBLAYOUT /etc/default/keyboard 2>/dev/null | cut -d'"' -f2)"
  step "Reconfiguring keyboard layout (current: ${cur:-unknown})"
  [ "$DRY_RUN" = true ] && { echo -e "${DIM}[dry-run]${NC} would run: sudo dpkg-reconfigure keyboard-configuration"; return 0; }
  ensure_sudo; sudo dpkg-reconfigure keyboard-configuration
  info "Keyboard layout is now: $(grep XKBLAYOUT /etc/default/keyboard 2>/dev/null | cut -d'"' -f2)"
}

sys_fix_brokenxfce() {
  is_installed_apt xfce4-settings || { skipn "broken-XFCE fix (xfce4-settings not installed — $(distro_label) desktop isn't XFCE)"; return 0; }
  ensure_sudo
  dry_or_run "Reinstalling xfce4-settings" sudo apt-get install --reinstall -y -qq xfce4-settings
  install_disable_power_mgmt
}

# Lin/WinPEAS release binaries → /opt/linpeas, /opt/winpeas (asset list
# comes from the GitHub releases API, so new builds are picked up).
_peas_opt_install() {
  local urls url f dest tmp
  urls="$(rf_gh_group peass-ng/PEASS-ng)"
  [ -n "$urls" ] || { echo "no release assets found"; return 1; }
  sudo mkdir -p /opt/linpeas /opt/winpeas
  while IFS= read -r url; do
    f="$(basename "$url")"
    case "$f" in
      linpeas*) dest=/opt/linpeas ;;
      win[Pp][Ee][Aa][Ss]*) dest=/opt/winpeas ;;
      *) continue ;;
    esac
    tmp="$(mktemp)" || return 1
    if rf_dl "$url" "$tmp"; then sudo install -m 755 "$tmp" "$dest/$f"; else rm -f "$tmp"; return 1; fi
    rm -f "$tmp"
  done <<<"$urls"
}
sys_install_peas_opt() {
  ensure_sudo; check_tool curl curl; check_tool wget wget
  dry_or_run "Downloading Lin/WinPEAS to /opt/linpeas and /opt/winpeas" _peas_opt_install
}

# Hypervisor guest additions, full version: reinstalls
# the right packages for the detected hypervisor, and for VirtualBox also
# installs the host's matching Guest Additions ISO + the vboxsf group.
_vbox_iso_install() {
  # private folder (mode 700): this runs as root, so nobody else may swap the file
  local ver d iso mnt run
  ver="$(sudo dmidecode 2>/dev/null | grep -i vboxver | grep -Eo '[[:digit:].]+' | tail -n1)"
  [ -n "$ver" ] || { echo "couldn't read the host VirtualBox version via dmidecode"; return 1; }
  d="$(mktemp -d)" || return 1
  iso="$d/additions.iso"; mnt="$d/mnt"; run="$d/VBoxLinuxAdditions.run"; mkdir "$mnt"
  rf_wget -q "https://download.virtualbox.org/virtualbox/${ver}/VBoxGuestAdditions_${ver}.iso" -O "$iso" || { rm -rf "$d"; return 1; }
  sudo mount -o loop,ro "$iso" "$mnt" || { rm -rf "$d"; return 1; }
  cp -f "$mnt/VBoxLinuxAdditions.run" "$run"; local rc=$?
  sudo umount "$mnt" || return 1   # never delete through a live mount
  if [ "$rc" -eq 0 ]; then
    chmod 700 "$run"; sudo "$run" install --force; rc=$?
    sudo /sbin/rcvboxadd quicksetup all 2>/dev/null
  fi
  rm -rf "$d"
  return $rc
}
sys_check_vm() {
  ensure_sudo
  is_installed_apt "linux-headers-$(uname -r)" || apt_install "linux-headers-$(uname -r)" || \
    warn "linux-headers-$(uname -r) isn't published yet for this kernel — continuing anyway."
  step "Hypervisor: $(virt_label)"
  case "$VIRT_TYPE" in
    "") info "Bare metal — no guest additions needed."; return 0 ;;
    oracle|virtualbox)
      dry_or_run "Reinstalling VirtualBox guest packages" sudo apt-get install --reinstall -y -qq virtualbox-dkms virtualbox-guest-x11
      sys_apt_ensure dmidecode
      dry_or_run "Installing host-matched VirtualBox Guest Additions" _vbox_iso_install
      if grep -qx vboxsf < <(id -nG | tr ' ' '\n'); then skip "vboxsf group membership"
      else dry_or_run "Adding $(whoami) to vboxsf (shared folders)" sudo adduser "$(whoami)" vboxsf
           warn "Log out and back in for shared-folder access."; fi
      warn "A reboot is required for VirtualBox guest additions." ;;
    vmware)
      is_installed_apt fuse && dry_or_run "Removing fuse (conflicts with open-vm-tools)" sudo apt-get remove -y -qq fuse
      dry_or_run "Reinstalling open-vm-tools-desktop + fuse3" sudo apt-get install --reinstall -y -qq open-vm-tools-desktop fuse3 ;;
    kvm|qemu)
      dry_or_run "Reinstalling spice-vdagent + qemu-guest-agent" sudo apt-get install --reinstall -y -qq spice-vdagent qemu-guest-agent ;;
    *) warn "Hypervisor '${VIRT_TYPE}' detected but no guest-additions recipe is known." ;;
  esac
}

# Upgrade: repair sources, make sure headers exist for every
# installed kernel, upgrade, then re-run the hypervisor step.
sys_fix_upgrade() {
  ensure_sudo
  step "Upgrade — apt upgrade with kernel headers and hypervisor handling"
  sys_fix_sources
  sys_apt_ensure dkms build-essential
  local latest k
  latest="$(find /lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | sort -V | tail -n1)"
  if [ -n "$latest" ] && apt_available "linux-headers-${latest}"; then sys_apt_ensure "linux-headers-${latest}"
  else warn "linux-headers-${latest:-?} isn't in the repo yet — skipping."; fi
  sys_apt_upgrade
  for k in $(find /lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | sort -V); do
    apt_available "linux-headers-${k}" && sys_apt_ensure "linux-headers-${k}"
  done
  sys_check_vm
}

# ── zsh: corrupt history file ──
# zsh stops loading ~/.zsh_history at the first NUL byte (a shell killed mid-write, a crash or a
# VM power-off leaves them). Checked with 'zsh -f' + SAVEHIST=0: a normal 'zsh -ic' would rewrite
# the file on exit and silently drop the damaged entries.
_hist_nuls() { LC_ALL=C tr -cd '\000' < "$1" | wc -c; }
_hist_loads() {  # file → 0 when zsh reads all of it
  [ "$(_hist_nuls "$1")" -eq 0 ] || return 1
  command -v zsh >/dev/null 2>&1 || return 0
  ! LC_ALL=C zsh -f -c 'HISTSIZE=1000000; SAVEHIST=0; fc -R "$1"' zsh "$1" 2>&1 | grep -q 'corrupt history'
}
sys_fix_history() {  # [--check | --reset]
  local f="$HOME/.zsh_history" mode="${1:-fix}" nuls before sig bak tmp try a
  case "$mode" in fix|--check|--reset) ;; *) error "Usage: ./${APP_CMD} fix history [--check|--reset]"; return 1 ;; esac
  section "zsh history"
  [ -e "$f" ] || { info "No ~/.zsh_history yet — nothing to fix."; return 0; }
  f="$(readlink -f "$f")"
  { [ -f "$f" ] && [ -r "$f" ] && [ -w "$f" ]; } || { error "Can't read and write $f — check its owner: ls -l $f"; return 1; }
  before="$(wc -l < "$f")"; nuls="$(_hist_nuls "$f")"
  if [ "$mode" != --reset ] && _hist_loads "$f"; then
    info "History is healthy (${before} lines, zsh loads all of it)."
    [ "$mode" = --check ] || _hist_private "$f"
    return 0
  fi
  if [ "$mode" != --reset ]; then
    warn "The history file is corrupt: ${nuls} NUL byte(s) in ${before} lines — zsh stops loading at the first one."
    [ "$mode" = --check ] && { note "Repair it with: ./${APP_CMD} fix history"; return 1; }
  fi
  if [ "$DRY_RUN" = true ]; then
    if [ "$mode" = --reset ]; then echo -e "${DIM}[dry-run]${NC} would back up ~/.zsh_history and start an empty one"
    else echo -e "${DIM}[dry-run]${NC} would back up ~/.zsh_history, remove the NUL bytes and check it with zsh"; fi
    return 0
  fi
  if [ "$mode" = --reset ] && [ "$ASSUME_YES" != true ]; then
    [ -t 0 ] || { warn "Not a terminal — re-run with --yes to start an empty history."; return 1; }
    read -rp "$(echo -e "${CYAN}?${NC} Start with an empty history (${before} lines go to a backup)? [y/N]: ")" a
    [[ "$a" =~ ^[Yy]$ ]] || { note "Nothing changed."; return 0; }
  fi
  # same folder (atomic mv) and mktemp's 600: history often holds passwords, so never in /tmp
  bak="$(mktemp "${f}.corrupt-backup-$(date +%Y%m%d-%H%M%S)-XXXX")" && tmp="$(mktemp "${f}.fixed-XXXXXX")" || { error "Can't write next to $f"; return 1; }
  for try in 1 2 3; do
    sig="$(stat -c '%s %y' "$f")"
    cat "$f" > "$bak" || { rm -f "$tmp"; error "Backup failed — nothing changed."; return 1; }
    if [ "$mode" = --reset ]; then : > "$tmp"
    else
      LC_ALL=C sed -e '/^\x00\x00*$/d' -e 's/\x00//g' "$bak" > "$tmp"
      if ! _hist_loads "$tmp" && command -v strings >/dev/null 2>&1; then   # other garbage: keep only printable text
        warn "Removing the NUL bytes wasn't enough — keeping the readable text only."
        strings -n 1 -eS "$bak" > "$tmp"
      fi
      if ! _hist_loads "$tmp" || [ ! -s "$tmp" ]; then
        rm -f "$tmp" "$bak"
        error "Couldn't repair it, so nothing was changed. Start fresh (with a backup): ./${APP_CMD} fix history --reset"; return 1
      fi
    fi
    # another terminal may have added a command meanwhile — then redo it with the new content
    [ "$(stat -c '%s %y' "$f")" = "$sig" ] && break
    [ "$try" = 3 ] && { rm -f "$tmp" "$bak"; error "Other terminals keep writing to the history. Close them and try again — nothing was changed."; return 1; }
  done
  mv -f "$tmp" "$f" || { rm -f "$tmp"; error "Couldn't replace $f — the backup is $bak"; return 1; }
  if [ "$mode" = --reset ]; then info "Started an empty ~/.zsh_history."
  else info "Repaired: $(wc -l < "$f") of ${before} lines kept, and zsh loads all of it."; fi
  note "Backup: ${bak/#$HOME/\~}  — it can hold passwords; once you're happy: rm ${bak/#$HOME/\~}"
  note "Open a new terminal to load the history."
  [ -f "$HOME/.zshrc" ] && ! grep -q 'HIST_FCNTL_LOCK' "$HOME/.zshrc" && note "To make this less likely, run ./${APP_CMD} shell again: it now adds file locking (HIST_FCNTL_LOCK)."
  return 0
}
_hist_private() {
  [ $(( 8#$(stat -c %a "$1") & 8#077 )) -ne 0 ] || return 0
  dry_or_run "Making ~/.zsh_history private (it can hold passwords)" chmod 600 "$1"
}

cmd_fix_list() {
  cat << EOF
${CYAN}FIXES${NC}  ./${APP_CMD} fix <item>
  history      Repair "zsh: corrupt history file" (backup first; --check only looks, --reset starts empty)
  signkey      Fix the Kali archive signing key (Kali only)
  timezone     Reconfigure the timezone
  keyboard     Reconfigure the keyboard layout
  upgrade      Same as './${APP_CMD} upgrade' — the full Kali/Parrot upgrade with a plan
  headers      Sources + headers for every kernel + apt upgrade + guest additions
  vm           Hypervisor guest additions (VirtualBox/VMware/QEMU), full reinstall
  hardware     Bare metal: microcode, firmware, GPU/Wi-Fi drivers, disk health, laptop power
  brokenxfce   Reinstall xfce4-settings and reset power management (XFCE only)
  peas         Download Lin/WinPEAS release binaries to /opt/linpeas and /opt/winpeas
  vscode       Install Microsoft VS Code
  grub         Add mitigations=off to GRUB (explicit opt-in on bare metal)
  smb          Allow SMBv1 (LANMAN1) in the smbclient config — for legacy lab targets
  ssh          Install the Kali SSH wide-compat client config (legacy algorithms)
EOF
}
cmd_fix() {
  case "${1:-}" in
    history|zsh-history) sys_fix_history "${2:-fix}" ;;
    signkey)         ensure_sudo; sys_kali_signingkey ;;
    timezone)        sys_fix_timezone ;;
    keyboard)        sys_fix_keyboard ;;
    upgrade)         cmd_upgrade ;;
    headers)         sys_fix_upgrade ;;
    vm|checkvm)      sys_check_vm ;;
    hardware)        sys_baremetal_setup ;;
    brokenxfce)      sys_fix_brokenxfce ;;
    peas)            sys_install_peas_opt ;;
    vscode)          ensure_sudo; sys_install_vscode ;;
    grub)            ensure_sudo; RF_OPTIN=1 sys_fix_grub ;;
    smb)             ensure_sudo; RF_OPTIN=1 sys_fix_smbconf ;;
    ssh)             ensure_sudo; RF_OPTIN=1 sys_fix_ssh_widecompat ;;
    ""|list|help)    cmd_fix_list ;;
    *)               error "Unknown fix: $1"; cmd_fix_list; return 1 ;;
  esac
}

# ── Interactive menu ─────────────────────────────────────────────
category_menu() {
  pipx_cache_load
  local cat="$1"
  if ui_interactive; then category_menu_ui "$cat"; return; fi
  while true; do
    clear 2>/dev/null || true
    local cat_installed cat_total
    scan_tool_counts
    IFS=/ read -r cat_installed cat_total <<<"${SCAN_CAT_COUNTS[$(cat_index "$cat")]}"
    local i=1
    local keys; read -ra keys <<<"${CATEGORY_TOOLS[$cat]}"
    banner_plain
    echo -e "${CYAN}${CATEGORY_LABEL[$cat]}${NC} ${DIM}(${cat_installed}/${cat_total} already installed)${NC}\n"
    i=1
    for key in "${keys[@]}"; do
      echo -e "  ${GREEN}${i})${NC} ${TOOL_NAME[$key]} $(tool_status_badge "$key")"
      echo -e "     ${DIM}${TOOL_DESC[$key]}${NC}"
      i=$((i+1))
    done
    echo ""
    echo -e "  ${YELLOW}A)${NC} Install ALL tools in this category"
    echo -e "  ${YELLOW}B)${NC} Back to categories"
    echo ""
    echo -e "  ${DIM}Number = install · u<number> (e.g. u3) = uninstall · A = install all · B = back${NC}"
    menu_read "${CYAN}?${NC} Choice: "

    case "$choice" in
      [Bb]|__eof__) return ;;
      [Aa])
        read -rp "$(echo -e "${CYAN}?${NC} Install all ${#keys[@]} tools in '${CATEGORY_LABEL[$cat]}'? (${cat_installed} already installed, $((cat_total - cat_installed)) to install) [y/N]: ")" confirm
        [[ "$confirm" =~ ^[Yy]$ ]] && install_category "$cat"
        read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _
        ;;
      '') ;;
      [Uu][0-9]*)
        local un="${choice#[Uu]}"
        if [ "$un" -ge 1 ] && [ "$un" -le "${#keys[@]}" ]; then
          uninstall_tool "${keys[$((un-1))]}"
          SCAN_DIRTY=1
          read -rp "$(echo -e "${DIM}Press Enter to continue...${NC}")" _
        else
          warn "Invalid choice."
          sleep 1
        fi
        ;;
      *[!0-9]*)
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

