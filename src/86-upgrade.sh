# ═════════════════════════════════════════════════════════════════
# SYSTEM UPGRADE — Kali Linux / Parrot Security
#
#   preflight  disk space, repo entries, interrupted dpkg, held packages, apt lock
#   refresh    apt-get update (a bad/expired Kali signing key is repaired and retried)
#   plan       apt-get -s full-upgrade: upgrades, new, REMOVALS, download size,
#              new kernel, Python minor-version change — shown before anything runs
#   apply      full-upgrade → autoremove --purge → autoclean → headers for the new kernel
#   after      pipx apps repaired if Python moved, reboot needed?, old kernels
# Both distros are rolling Debian derivatives whose docs say full-upgrade
# (dist-upgrade), not plain upgrade: plain upgrade holds back anything that
# needs a new dependency or a removal, which is exactly how Kali/Parrot ship.
# ═════════════════════════════════════════════════════════════════
UPG_UP=0; UPG_NEW=0; UPG_RM=(); UPG_KERNEL=""; UPG_PY=""; UPG_DL=0; UPG_HELD=()

os_pretty() { ( . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown}" ); }
newest_kernel() { find /lib/modules -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | sort -V | tail -n1; }
py_minor() { python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null; }
apt_lists_age_h() {
  local n; n="$(stat -c %Y /var/lib/apt/lists/*Packages* 2>/dev/null | sort -n | tail -1)"
  [ -n "$n" ] && echo $(( ($(date +%s) - n) / 3600 )) || echo "?"
}

upg_preflight() {
  local check="$1" free
  section "Preflight"
  if [ "$DISTRO_SUPPORTED" = true ]; then kv ok System "$(os_pretty) · $(virt_label)"
  else kv warn System "$(os_pretty) — not Kali/Parrot; treating it as plain Debian"; fi
  free="$(df -Pm / | awk 'NR==2{print $4}')"
  if [ "${free:-0}" -lt 3072 ]; then kv warn "Disk" "only $((free / 1024)) GB free on / — a large upgrade can need several GB (try: sudo apt-get clean)"
  else kv ok "Disk" "$((free / 1024)) GB free on /"; fi
  if is_kali; then
    if kali_sources_file; then kv ok Repository "kali-rolling ($KALI_SRC_FILE)"
    else kv warn Repository "no kali-rolling entry found — check /etc/apt/sources.list(.d) or run ./${APP_CMD} fix-missing"; fi
  elif is_parrot; then
    if grep -rqsiE '^[^#]*(deb |URIs:).*parrot' /etc/apt/sources.list /etc/apt/sources.list.d/; then kv ok Repository "Parrot repository configured"
    else kv warn Repository "no Parrot repository entry found in /etc/apt/sources.list(.d)"; fi
  fi
  mapfile -t UPG_HELD < <(apt-mark showhold 2>/dev/null)
  [ "${#UPG_HELD[@]}" -gt 0 ] && kv info "Held" "${#UPG_HELD[@]} package(s) held on purpose — they stay as they are: ${UPG_HELD[*]:0:6}"
  if [ -n "$(ls -A /var/lib/dpkg/updates 2>/dev/null)" ]; then
    kv warn dpkg "a previous install was interrupted"
    if [ "$check" = true ]; then note "It will be finished first (dpkg --configure -a) when you run the upgrade."
    else dry_or_run "Finishing the interrupted install (dpkg --configure -a)" sudo dpkg --configure -a; fi
  else kv ok dpkg "no interrupted installs"; fi
  [ "$check" = true ] || apt_wait_lock
  return 0
}

upg_refresh() {
  local log rc out
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would run: sudo apt-get update"; return 0; fi
  log="$(mktemp)"
  # shellcheck disable=SC2024  # the log is ours on purpose; apt itself runs as root
  ( LC_ALL=C sudo apt-get update > "$log" 2>&1 ) & spinner $! "Refreshing package lists (apt-get update)" "$log"; rc=$?
  out="$(cat "$log")"; rm -f "$log"; rf_log_open; rf_log "$out"
  if grep -qE 'NO_PUBKEY|EXPKEYSIG|KEYEXPIRED|is not signed|invalid signature' <<<"$out"; then
    warn "apt couldn't verify a repository signature."
    if is_kali; then
      note "Re-installing the Kali archive keyring (fingerprint-checked) and retrying…"
      sys_kali_signingkey
      log="$(mktemp)"
      # shellcheck disable=SC2024
      ( LC_ALL=C sudo apt-get update > "$log" 2>&1 ) & spinner $! "Refreshing package lists again" "$log"; rc=$?
      out="$(cat "$log")"; rm -f "$log"
    elif is_parrot; then
      note "On Parrot: sudo apt-get install --reinstall parrot-archive-keyring   then run this again."
    fi
  fi
  if [ "$rc" -ne 0 ] || grep -qE '^(E:|Err:)' <<<"$out"; then
    error "apt-get update reported errors:"
    grep -E '^(E:|Err:|W:)' <<<"$out" | head -n 8 | sed 's/^/      /'
    return 1
  fi
  return 0
}

upg_plan() {
  local sim old new
  sim="$(LC_ALL=C apt-get -s -o Debug::NoLocking=1 full-upgrade 2>/dev/null)"
  UPG_UP="$(grep -cE '^Inst [^ ]+ \[' <<<"$sim")"
  UPG_NEW="$(grep -E '^Inst ' <<<"$sim" | grep -cvE '^Inst [^ ]+ \[')"
  mapfile -t UPG_RM < <(sed -nE 's/^Remv ([^ ]+).*/\1/p' <<<"$sim")
  UPG_KERNEL="$(sed -nE 's/^Inst (linux-image-[0-9][^ ]*) .*/\1/p' <<<"$sim" | head -1)"
  UPG_PY=""
  read -r old new < <(sed -nE 's/^Inst python3 \[([0-9]+\.[0-9]+)[^]]*\] \(([0-9]+\.[0-9]+).*/\1 \2/p' <<<"$sim")
  [ -n "${old:-}" ] && [ "$old" != "$new" ] && UPG_PY="$old → $new"
  UPG_DL="$(LC_ALL=C apt-get --print-uris -qq -o Debug::NoLocking=1 full-upgrade 2>/dev/null | awk '{s += $3} END {print s + 0}')"
}

upg_show_plan() {
  local n=$(( UPG_UP + UPG_NEW + ${#UPG_RM[@]} )) r
  section "Plan"
  kv info "Upgrade" "${BOLD}${UPG_UP}${NC} package(s)"
  kv info "Install" "${UPG_NEW} new package(s) (new dependencies)"
  if [ "${#UPG_RM[@]}" -gt 0 ]; then kv warn "Remove" "${RED}${#UPG_RM[@]} package(s)${NC} — listed below, read them"
  else kv ok "Remove" "nothing"; fi
  [ "$n" -gt 0 ] && kv info "Download" "$(numfmt --to=iec --suffix=B "${UPG_DL:-0}" 2>/dev/null || echo "${UPG_DL} bytes")"
  [ -n "$UPG_KERNEL" ] && kv warn "Kernel" "new kernel ${UPG_KERNEL#linux-image-} — reboot afterwards"
  [ -n "$UPG_PY" ] && kv warn "Python" "$UPG_PY — pipx apps will be repaired automatically afterwards"
  if [ "${#UPG_RM[@]}" -gt 0 ]; then
    echo ""
    for r in "${UPG_RM[@]:0:25}"; do echo -e "      ${RED}−${NC} $r"; done
    [ "${#UPG_RM[@]}" -gt 25 ] && echo -e "      ${DIM}… and $(( ${#UPG_RM[@]} - 25 )) more${NC}"
  fi
  return 0
}

upg_apply() {
  local py0 py1 k
  py0="$(py_minor)"
  section "Upgrade"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would run: sudo apt-get -y full-upgrade (local config files kept)"
    echo -e "${DIM}[dry-run]${NC} would run: sudo apt-get -y autoremove --purge, then sudo apt-get -y autoclean"
    echo -e "${DIM}[dry-run]${NC} would add linux-headers for the newest kernel, repair broken pipx apps, and check whether a reboot is needed"
    return 0
  fi
  run_step "Upgrading $(distro_label): ${UPG_UP} upgrades, ${UPG_NEW} new, ${#UPG_RM[@]} removals" sudo apt-get -y full-upgrade || {
    error "The upgrade stopped part-way."
    note "Fix it with: ./${APP_CMD} maintenance fixbroken   then run ./${APP_CMD} upgrade again (it carries on where it stopped)."
    return 1
  }
  run_step "Removing packages nothing needs any more" sudo apt-get -y autoremove --purge
  run_step "Clearing outdated downloaded .deb files" sudo apt-get -y autoclean
  k="$(newest_kernel)"
  if [ -n "$k" ] && ! dpkg -s "linux-headers-$k" >/dev/null 2>&1 && apt_available "linux-headers-$k"; then
    sys_apt_ensure "linux-headers-$k"     # DKMS modules (VirtualBox/VMware guest, Wi-Fi, NVIDIA) rebuild against these
  fi
  py1="$(py_minor)"
  if [ "$py0" != "$py1" ]; then section "Python $py0 → $py1"; tc_pipx_repair
  else tc_pipx_repair quiet; fi
  pipx_cache_clear; SCAN_DIRTY=1
  return 0
}

upg_after() {
  local k run old
  section "Result"
  kv ok System "$(os_pretty)"
  k="$(newest_kernel)"; run="$(uname -r)"
  if [ -f /run/reboot-required ] || { [ -n "$k" ] && [ "$k" != "$run" ]; }; then
    kv warn Reboot "needed — running $run, newest installed ${k:-?}$([ -f /run/reboot-required.pkgs ] && echo " (for: $(sort -u /run/reboot-required.pkgs | head -5 | tr '\n' ' '))")"
  else kv ok Reboot "not needed"; fi
  old="$(dpkg-query -W -f='${Status} ${Package}\n' 'linux-image-[0-9]*' 2>/dev/null | awk '/^install ok installed/{print $4}' | grep -vc -- "$run")"
  [ "${old:-0}" -gt 1 ] && kv info "Old kernels" "$old installed besides the running one — 'sudo apt-get autoremove --purge' clears the ones apt no longer needs after you reboot"
  [ -n "$RF_LOG" ] && kv info Log "$RF_LOG"
  return 0
}

cmd_upgrade_help() {
  cat <<EOF
${CYAN}SYSTEM UPGRADE${NC}  ./${APP_CMD} upgrade [--check] [--no-refresh] [--yes]
  (no option)     Preflight, apt update, show the plan (upgrades, removals, download size,
                  new kernel, Python change), ask, then full-upgrade + autoremove + autoclean,
                  kernel headers, pipx repair and a reboot check
  --check         Preview only — refreshes the lists and shows the plan, changes nothing
  --no-refresh    Use the current package lists (no apt-get update)
  --yes           Don't ask (needed when not on a terminal)
EOF
}

cmd_upgrade() {
  local check=false refresh=true a ans n
  for a in "$@"; do
    case "$a" in
      --check|check|preview|-n) check=true ;;
      --no-refresh) refresh=false ;;
      -h|--help|help) cmd_upgrade_help; return 0 ;;
      *) error "Unknown option: $a"; cmd_upgrade_help; return 1 ;;
    esac
  done
  if [ "$check" = true ]; then
    echo -e "${BOLD}System upgrade preview${NC} ${DIM}— $(distro_label) · nothing will be changed${NC}"
  else
    echo -e "${BOLD}System upgrade${NC} ${DIM}— $(distro_label)${NC}"
  fi
  if [ "$refresh" = true ] && [ "$check" = true ] && [ "$(id -u)" -ne 0 ] && ! sudo -n true 2>/dev/null && [ ! -t 0 ]; then
    refresh=false; warn "No sudo without a password here — using the current package lists ($(apt_lists_age_h) h old)."
  fi
  [ "$refresh" = true ] && ensure_sudo
  upg_preflight "$check"
  if [ "$refresh" = true ]; then upg_refresh || return 1
  else note "Package lists are $(apt_lists_age_h) h old (--no-refresh)."; fi
  upg_plan; upg_show_plan
  n=$(( UPG_UP + UPG_NEW + ${#UPG_RM[@]} ))
  if [ "$n" -eq 0 ]; then
    echo ""; info "$(distro_label) is up to date."
    [ "$check" = true ] || upg_after
    return 0
  fi
  if [ "$check" = true ]; then echo ""; note "Preview only. Apply it with: ./${APP_CMD} upgrade"; return 0; fi
  if [ "$DRY_RUN" != true ] && [ "$ASSUME_YES" != true ]; then
    if [ ! -t 0 ]; then error "Not a terminal — re-run with --yes to apply the upgrade unattended."; return 1; fi
    echo ""
    if [ "${#UPG_RM[@]}" -gt 0 ]; then
      read -rp "$(echo -e "${YELLOW}?${NC} This removes ${RED}${#UPG_RM[@]}${NC} package(s). Type ${BOLD}yes${NC} to upgrade: ")" ans
      [ "$ans" = yes ] || { warn "Cancelled — nothing changed."; return 0; }
    else
      read -rp "$(echo -e "${CYAN}?${NC} Upgrade ${n} package(s) now? [y/N]: ")" ans
      [[ "$ans" =~ ^[Yy]$ ]] || { warn "Cancelled — nothing changed."; return 0; }
    fi
  fi
  upg_apply || return 1
  [ "$DRY_RUN" = true ] || upg_after
}

