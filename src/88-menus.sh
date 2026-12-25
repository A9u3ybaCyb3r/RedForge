# ═════════════════════════════════════════════════════════════════
# MENUS for the two modules above
# ═════════════════════════════════════════════════════════════════
# multi-select picker for one Nim package set; Enter installs the ticked ones
nim_pkg_picker() {
  local set="$1" list p picks=() i
  [ "$set" = windows ] && list="$NIM_PKGS_WINDOWS" || list="$NIM_PKGS_LINUX"
  ui_reset
  UI_HDRFN=ui_header_main; UI_TITLE="Nim packages for ${set^}"
  for p in $list; do
    if nim_pkg_installed "$p"; then ui_item "$p" "$p" "${NIM_PKG_DESC[$p]:-}" "✓ installed" "$GREEN" 0 1
    else ui_item "$p" "$p" "${NIM_PKG_DESC[$p]:-}" "○ not installed" "$DIM" 1 0; fi
  done
  UI_MODE=multi
  UI_HINT="↑↓ move · space tick · a all missing · n none · enter install · esc back"
  ui_run
  [ "$UI_RET" = enter ] || return 1   # Esc: straight back to the menu, no "press Enter"
  for ((i = 0; i < UI_N; i++)); do [ "${UI_SEL[$i]}" = 1 ] && picks+=("${UI_VAL[$i]}"); done
  clear 2>/dev/null || true
  [ "${#picks[@]}" -gt 0 ] || { warn "Nothing ticked."; return 0; }
  tc_nim_packages custom "${picks[@]}"
}

toolchain_menu_ui() {
  local start="" q pv gv rv nv sb broken nw nl p
  while true; do
    pv="$(pipx_ver)"; gv="$(command -v go >/dev/null 2>&1 && go version | awk '{print $3}')"
    rv="$(rust_installed && rust_ver)"; nv="$(nim_ver)"; sb="$(shell_block_state)"
    broken="$(command -v pipx >/dev/null 2>&1 && pipx_broken | grep -c .)"
    nw=0; for p in $NIM_PKGS_WINDOWS; do nim_pkg_installed "$p" && nw=$((nw + 1)); done
    nl=0; for p in $NIM_PKGS_LINUX; do nim_pkg_installed "$p" && nl=$((nl + 1)); done
    ui_reset
    UI_HDRFN=ui_header_main; UI_TITLE="Dev toolchains"
    ui_head "OVERVIEW"
    ui_item "Show status" status "Versions, health and shell integration of pipx, Go, Rust and Nim. Changes nothing." "" ""
    ui_item "Set up everything" all "pipx, Go, Rust with the Windows target, Nim with the Windows and Linux packages, and the shell PATH block." "" ""
    ui_head "PYTHON APPS (PIPX)"
    ui_item "Set up pipx" pipx_setup "pipx + argcomplete from apt, ~/.local/bin on PATH and pipx <Tab> completion in zsh and bash." "${pv:-✘}" "$([ -n "$pv" ] && echo "$GREEN" || echo "$DIM")"
    ui_item "Upgrade all pipx apps" pipx_up "pipx upgrade-all — every app to its newest release." "" ""
    ui_item "Repair apps after a Python upgrade" pipx_fix "Reinstalls apps whose virtualenv points at a Python that no longer exists (happens when Kali/Parrot move to a new Python)." "${broken:-0} broken" "$([ "${broken:-0}" -gt 0 ] && echo "$YELLOW" || echo "$DIM")"
    ui_item "Install a Python app…" pipx_inst "Any PyPI name or git+https://… URL, in its own virtualenv." "" ""
    ui_head "GO"
    ui_item "Set up Go" go_setup "golang-go from apt; the go-install directory ($(home_rel "$GO_BIN")) on PATH." "${gv:-✘}" "$([ -n "$gv" ] && echo "$GREEN" || echo "$DIM")"
    ui_head "RUST"
    ui_item "Install Rust (rustup, stable)" rust_setup "Pinned rustup-init into ~/.cargo for your user, added to your shell, then a test build." "${rv:-✘}" "$([ -n "$rv" ] && echo "$GREEN" || echo "$DIM")"
    ui_item "Add the Windows target" rust_win "$RUST_WIN_TARGET + mingw-w64, then test-builds a Windows .exe." "$(rust_has_win && echo "✓ added" || echo "○")" "$(rust_has_win && echo "$GREEN" || echo "$DIM")"
    ui_item "Update Rust" rust_up "rustup self update + rustup update." "" ""
    ui_head "NIM"
    ui_item "Install Nim $NIM_VERSION" nim_setup "Pinned upstream build in ~/.local/share/nim, gcc and mingw-w64 for Windows cross-compiling, both package sets, then test builds." "${nv:-✘}" "$([ "$nv" = "$NIM_VERSION" ] && echo "$GREEN" || echo "$DIM")"
    ui_item "Packages for Windows…" nim_win "Pick from: $NIM_PKGS_WINDOWS" "${nw}/$(wc -w <<<"$NIM_PKGS_WINDOWS")" "$DIM"
    ui_item "Packages for Linux…" nim_lin "Pick from: $NIM_PKGS_LINUX" "${nl}/$(wc -w <<<"$NIM_PKGS_LINUX")" "$DIM"
    ui_item "Add any nimble package…" nim_add "Type one or more nimble package names." "" ""
    ui_item "Test-build Linux + Windows binaries" nim_verify "Compiles a Linux binary and a winim Windows .exe to prove the toolchain works." "" ""
    ui_item "Update Nim + packages" nim_up "Moves to the pinned Nim version if it changed and refreshes installed packages." "" ""
    ui_head "SHELL"
    ui_item "Put toolchains on your shell PATH" shell "One managed block in ~/.zshrc and ~/.bashrc (backed up first)." "${sb:-○}" "$([ -n "$sb" ] && echo "$GREEN" || echo "$DIM")"
    ui_item "Back" back "" "" ""
    UI_HINT="↑↓ move · enter run · esc back"; UI_START="$start"
    ui_run
    [ "$UI_RET" = enter ] || return 0
    start="$UI_PICK"; clear 2>/dev/null || true
    case "${UI_VAL[$UI_PICK]}" in
      status)     tc_status; pauseenter ;;
      all)        cmd_toolchain all; pauseenter ;;
      pipx_setup) tc_pipx_setup; pauseenter ;;
      pipx_up)    tc_pipx_upgrade; pauseenter ;;
      pipx_fix)   section "pipx — repair"; tc_pipx_repair; pauseenter ;;
      pipx_inst)  read -rp "$(echo -e "${CYAN}?${NC} PyPI name or git+https URL: ")" q; [ -n "$q" ] && tc_pipx_install "$q"; pauseenter ;;
      go_setup)   tc_go_setup; pauseenter ;;
      rust_setup) tc_rust_setup; pauseenter ;;
      rust_win)   tc_rust_windows; pauseenter ;;
      rust_up)    tc_rust_update; pauseenter ;;
      nim_setup)  cmd_toolchain nim setup; pauseenter ;;
      nim_win)    nim_pkg_picker windows && pauseenter ;;
      nim_lin)    nim_pkg_picker linux && pauseenter ;;
      nim_add)    read -rp "$(echo -e "${CYAN}?${NC} nimble package name(s): ")" q; [ -n "$q" ] && { read -ra _p <<<"$q"; tc_nim_packages custom "${_p[@]}"; }; pauseenter ;;
      nim_verify) tc_nim_verify; pauseenter ;;
      nim_up)     tc_nim_update; pauseenter ;;
      shell)      section "Shell PATH block"; shell_paths_install force; pauseenter ;;
      back)       return 0 ;;
    esac
  done
}

system_menu_ui() {
  local start=""
  while true; do
    ui_reset
    UI_HDRFN=ui_header_main; UI_TITLE="System & maintenance"
    ui_head "SETUP"
    ui_item "Fix missing (full parity)" fix "The full fix-missing bundle: system fixes, dev packages and core tools." "" ""
    ui_item "$GUEST_LABEL" guest "Guest additions for your hypervisor on a VM; drivers, firmware and microcode on bare metal." "" ""
    ui_item "Docker / Podman setup" container "Install a container engine and compose." "" ""
    ui_item "Identity (new user + hostname)" identity "Replace the default kali/parrot user and set a hostname." "" ""
    ui_item "Fastest-mirror speedtest" mirror "Ping and speed-test Kali mirrors, then rewrite your apt sources on confirm." "" ""
    ui_item "Enable root login (opt-in)" root "Interactive and gated; only for disposable lab VMs." "" ""
    ui_head "APT"
    ui_item "apt update" a_update "Refresh package lists." "" ""
    ui_item "apt upgrade" a_upgrade "Upgrade installed packages." "" ""
    ui_item "apt autoremove" a_autoremove "Remove packages nothing needs any more." "" ""
    ui_item "apt --fix-broken install" a_fixbroken "Repair interrupted or broken installs." "" ""
    ui_item "All of the above" a_all "update, upgrade, autoremove, then fix-broken." "" ""
    ui_head "FIXES"
    ui_item "Upgrade $(distro_short) (full-upgrade, with plan)" f_upgrade "Preflight, plan (removals, kernel, Python), full-upgrade, cleanup, headers, pipx repair, reboot check." "" ""
    ui_item "Preview the $(distro_short) upgrade" f_upcheck "Refreshes the package lists and shows what an upgrade would change. Changes nothing." "" ""
    ui_item "Re-sync kernel headers + guest additions" f_headers "Sources fix, headers for every installed kernel, apt upgrade, then guest additions — for a VM whose shared folders/clipboard broke." "" ""
    ui_item "Corrupt zsh history" f_hist "Repairs 'zsh: corrupt history file': backs up ~/.zsh_history, removes the damaged bytes and checks that zsh loads it all." "" ""
    ui_item "Reconfigure timezone" f_tz "" "" ""
    ui_item "Reconfigure keyboard" f_kb "" "" ""
    ui_item "Lin/WinPEAS → /opt" f_peas "Copy linPEAS/winPEAS into /opt." "" ""
    ui_item "Broken-XFCE fix" f_xfce "" "" ""
    ui_item "Kali signing key" f_key "Refresh the Kali archive signing key." "" ""
    ui_item "Install VS Code" f_code "Adds the Microsoft apt repo and installs code." "" ""
    ui_item "Back" back "" "" ""
    UI_HINT="↑↓ move · enter run · esc back"; UI_START="$start"
    ui_run
    [ "$UI_RET" = enter ] || return 0
    start="$UI_PICK"; clear 2>/dev/null || true
    case "${UI_VAL[$UI_PICK]}" in
      fix)        SCAN_DIRTY=1; report_begin; sys_fix_missing; run_report; pauseenter ;;
      guest)      SCAN_DIRTY=1; sys_vm_guest_tools; pauseenter ;;
      container)  sys_install_container_engine; pauseenter ;;
      identity)   identity_menu ;;
      mirror)     sys_mirror_speedtest; pauseenter ;;
      root)       SCAN_DIRTY=1; sys_enable_root_login; pauseenter ;;
      a_update)   sys_apt_update; pauseenter ;;
      a_upgrade)  sys_apt_upgrade; pauseenter ;;
      a_autoremove) sys_apt_autoremove; pauseenter ;;
      a_fixbroken) sys_apt_fixbroken; pauseenter ;;
      a_all)      sys_apt_update; sys_apt_upgrade; sys_apt_autoremove; sys_apt_fixbroken; pauseenter ;;
      f_upgrade)  cmd_upgrade; pauseenter ;;
      f_headers)  sys_fix_upgrade; pauseenter ;;
      f_upcheck)  cmd_upgrade --check; pauseenter ;;
      f_hist)     sys_fix_history; pauseenter ;;
      f_tz)       sys_fix_timezone; pauseenter ;;
      f_kb)       sys_fix_keyboard; pauseenter ;;
      f_peas)     sys_install_peas_opt; pauseenter ;;
      f_xfce)     sys_fix_brokenxfce; pauseenter ;;
      f_key)      ensure_sudo; sys_kali_signingkey; pauseenter ;;
      f_code)     ensure_sudo; sys_install_vscode; pauseenter ;;
      back)       return 0 ;;
    esac
  done
}

distro_short() { case "$DISTRO_ID" in kali) echo Kali ;; parrot) echo Parrot ;; *) echo "the system" ;; esac; }
# "3/4" — how many of pipx, Go, Rust (rustup), Nim are installed
tc_summary() {
  local n=0
  command -v pipx >/dev/null 2>&1 && n=$((n + 1)); command -v go >/dev/null 2>&1 && n=$((n + 1))
  rust_installed && n=$((n + 1)); [ -n "$(nim_ver)" ] && n=$((n + 1))
  echo "$n/4"
}

# ── main menu ──
move_menu() {
  local a f
  section "Move my setup"
  echo -e "  ${GREEN}1)${NC} Export — save this machine's setup in one file"
  echo -e "  ${GREEN}2)${NC} Import — load a file made on another machine\n"
  read -rp "$(echo -e "${CYAN}?${NC} Choice (Enter = cancel): ")" a || return 0
  case "$a" in
    1) cmd_export ;;
    2) read -rep "$(echo -e "${CYAN}?${NC} File: ")" f || return 0
       [ -n "$f" ] && cmd_import "${f/#\~/$HOME}"; SCAN_DIRTY=1 ;;
    *) note "Cancelled." ;;
  esac
}
main_menu_ui() {
  local cat ci ct n inst start="" q pend
  while true; do
    scan_tool_counts
    n="$(wc -w <<<"$MY_TOOLSET")"; inst="$(toolset_installed_count)"
    ui_reset
    UI_HDRFN=ui_header_main
    ui_head "SETUP"
    ui_item "$NEWSYS_LABEL" newvm "First run: signing key, sources, dev packages, rockyou, shell PATH, docker compose, Chrome/Ghidra/VS Code, core tools, then your toolset and guest tools / hardware setup." "first run" "$DIM"
    ui_item "Identity — your username + hostname" identity "Rename the default kali/parrot user to your own name (UID, groups, files and home kept) and set the machine's hostname. Guided, 3 short stages." "$(case "$(id_next_stage)" in init) echo "default user" ;; rename) echo "stage 2 of 3" ;; cleanup) echo "stage 3 of 3" ;; *) echo "✓ $(whoami)" ;; esac)" "$DIM"
    ui_item "My toolset" toolset "Install, modify or run an engagement install (toolset first, then extras). Currently ${n} tools, ${inst} installed." "${inst}/${n}" "$GREEN"
    ui_head "TOOLS BY CATEGORY"
    for cat in "${CATEGORY_KEYS[@]}"; do
      IFS=/ read -r ci ct <<<"${SCAN_CAT_COUNTS[$(cat_index "$cat")]}"
      local col="$DIM"; [ "$ci" -gt 0 ] && col="$YELLOW"; [ "$ci" -eq "$ct" ] && col="$GREEN"
      ui_item "${CATEGORY_LABEL[$cat]}" "cat:$cat" "Browse ${ct} tools — tick several and install them together. ${ci} already installed." "${ci}/${ct}" "$col"
    done
    ui_item "My custom tools" custom "Add your own tool: type its name and install command, and RedForge installs, checks, updates and removes it like the built-in ones." "$([ "${#CUSTOM_KEYS[@]}" -gt 0 ] && echo "${#CUSTOM_KEYS[@]}" || echo "add one")" "$DIM"
    ui_head "KEEP CURRENT"
    ui_item "Upgrade $(distro_short) (system packages)" sysup "Preflight, apt update, then shows the plan (upgrades, removals, download size, new kernel, Python change) and asks before a full-upgrade. Cleans up, repairs pipx apps and says if a reboot is needed." "" ""
    pend="$(pending_count)"
    [ "$pend" -gt 0 ] && ui_item "Finish interrupted installs" retry "Installs the ${pend} tool(s) that failed or were cut short last time." "${pend} left" "$YELLOW"
    ui_item "Check for outdated tools" outdated "Compares what you installed against apt, PyPI, git pins and Go versions. Read-only." "" ""
    ui_item "Update outdated tools" update "Finds outdated tools, then lets you tick which ones to update (apt, pipx, git clones, Go)." "" ""
    ui_head "DEV TOOLCHAINS"
    ui_item "pipx · Go · Rust · Nim" dev "Python apps (pipx), Go, Rust with a Windows target, Nim with Windows-API (winim) and Linux packages — plus the shell PATH for all of them." "$(tc_summary)" "$DIM"
    ui_head "SYSTEM & MORE"
    ui_item "System & maintenance" maint "Fix missing, VM guest tools / hardware, apt maintenance, mirror speedtest, Docker/Podman, identity, root login, timezone, keyboard." "" ""
    ui_item "Shell — prompt style, colors, extras" shell "Pick a prompt style and color theme with a live preview (Classic, Exegol, Pentest HUD, Minimal, Powerline, Starship), plus extras. Autosuggestions, fzf and history always. Backs up ~/.zshrc first." "$(shell_conf_load; echo "$PROMPT_STYLE")" "$DIM"
    ui_item "Terminal background" terminal "QTerminal's background: a solid dark tint matching your shell theme, pure black, or Kali's see-through default — and how see-through it is." "$(c="$(qterm_ini_get colorScheme 2>/dev/null)"; echo "${c#RedForge-}")" "$DIM"
    ui_item "Wallpaper + login background" wallpaper "Set an image (Sith-Darkside-Hacker ships with RedForge, or any of yours) as the desktop wallpaper and the login screen background. Restore puts the originals back." "" ""
    ui_item "Preview all styles and themes" styles "Every prompt style, every color theme and the Starship presets, each with a typed command in its colors. Changes nothing — then pick one with 'Shell'." "" ""
    ui_item "Restore ~/.zshrc" restore "Roll ~/.zshrc back to a backup taken before 'shell' or a PATH-block change." "" ""
    ui_item "Remove the shell setup" unshell "Takes RedForge's prompt, history settings and extras out of ~/.zshrc, and its part in Bash, tmux and PowerShell (backups first). Your own lines stay." "" ""
    ui_item "Doctor (environment check)" doctor "Distro, platform, containers, toolchains, Impacket and key dependencies." "" ""
    ui_item "Move my setup (export / import)" move "Save your custom tools, toolset, shell settings and installed-tools list in one file, or load that file here." "" ""
    ui_item "Update RedForge itself" selfup "Gets the current version from GitHub: shows what changed, asks, and keeps a backup." "v${VERSION}" "$DIM"
    ui_item "Install EVERYTHING" all "Installs every tool in every category. Takes a long time." "" ""
    ui_item "Uninstall a tool" uninstall "Remove an installed tool (asks first)." "" ""
    ui_item "Help" help "All commands and options." "" ""
    ui_item "Quit" quit "" "" ""
    UI_KEYS="/"; UI_START="$start"
    UI_HINT="↑↓ move · enter open · / search · esc/q quit"
    ui_run
    case "$UI_RET" in
      eof|cancel) echo "Bye."; exit 0 ;;
      key) start="$UI_PICK"; clear 2>/dev/null || true; read -rp "$(echo -e "${CYAN}?${NC} Search for: ")" q; [ -n "$q" ] && menu_search "$q"; pauseenter; continue ;;
    esac
    start="$UI_PICK"
    clear 2>/dev/null || true
    case "${UI_VAL[$UI_PICK]}" in
      cat:*)     category_menu_ui "${UI_VAL[$UI_PICK]#cat:}" ;;
      newvm)     SCAN_DIRTY=1; sys_new_vm_setup; pauseenter ;;
      identity)  identity_menu ;;
      toolset)   toolset_menu_ui ;;
      custom)    custom_menu_ui ;;
      retry)     cmd_retry; SCAN_DIRTY=1; start=""; pauseenter ;;
      outdated)  cmd_outdated; pauseenter ;;
      move)      move_menu; pauseenter ;;
      selfup)    cmd_self_update; pauseenter ;;
      update)    update_menu_ui ;;
      sysup)     cmd_upgrade; SCAN_DIRTY=1; pauseenter ;;
      dev)       toolchain_menu_ui; SCAN_DIRTY=1 ;;
      maint)     system_menu_ui ;;
      all)
        read -rp "$(echo -e "${CYAN}?${NC} Install EVERY tool in EVERY category? (${SCAN_INST}/${SCAN_TOTAL} already installed) This takes a while. [y/N]: ")" q
        [[ "$q" =~ ^[Yy]$ ]] && install_everything
        SCAN_DIRTY=1; pauseenter ;;
      uninstall) menu_uninstall; SCAN_DIRTY=1; pauseenter ;;
      shell)     cmd_shell; SCAN_DIRTY=1; pauseenter ;;
      styles)    shell_styles_menu ;;
      terminal)  term_menu_ui ;;
      wallpaper) wallpaper_menu_ui ;;
      restore)   cmd_shell_restore; pauseenter ;;
      unshell)   cmd_shell_remove; pauseenter ;;
      doctor)    cmd_doctor; pauseenter ;;
      help)      cmd_help; pauseenter ;;
      quit)      echo "Bye."; exit 0 ;;
    esac
  done
}

# Menu entry: the same view as `redforge shell styles`, paged so the long list can be scrolled.
shell_styles_menu() {
  if ! command -v starship >/dev/null 2>&1 || ! rf_has_glyph_font || ! rf_has_nerd_font; then
    shell_preview_deps starship || true
    _RF_PREVIEW=()
  fi
  if [ -t 1 ] && command -v less >/dev/null 2>&1; then
    echo -e "  ${DIM}Opening the preview — ↑↓ / PgUp PgDn scroll, q goes back to the menu.${NC}"
    sleep 1
    RF_STYLES_NODEPS=1 cmd_shell_styles 2>&1 | less -RX
  else
    RF_STYLES_NODEPS=1 cmd_shell_styles
    pauseenter
  fi
}

uninstall_tool() {
  _uninstall_tool_impl "$@"
  local rc=$?
  pipx_cache_clear
  state_forget_if_gone "$1"
  return $rc
}

# Main-menu "U": ask for a tool by key or name, then uninstall it.
menu_uninstall() {
  local q k cat hits=()
  read -rp "$(echo -e "${CYAN}?${NC} Uninstall which tool? (key or name, e.g. remmina): ")" q
  [ -n "$q" ] || return 0
  for cat in "${CATEGORY_KEYS[@]}"; do
    for k in ${CATEGORY_TOOLS[$cat]}; do
      if [ "${k,,}" = "${q,,}" ] || [ "${TOOL_NAME[$k],,}" = "${q,,}" ]; then hits=("$k"); break 2; fi
      [[ "${k,,} ${TOOL_NAME[$k],,}" == *"${q,,}"* ]] && hits+=("$k")
    done
  done
  case ${#hits[@]} in
    0) warn "No tool matches '$q' — try /$q to search." ;;
    1) uninstall_tool "${hits[0]}" ;;
    *) warn "'$q' matches several tools — be more specific:"
       for k in "${hits[@]:0:12}"; do echo -e "    ${GREEN}${k}${NC}  ${DIM}${TOOL_NAME[$k]}${NC}"; done ;;
  esac
}

main_menu() {
  if ui_interactive; then main_menu_ui; return; fi
  while true; do
    clear 2>/dev/null || true
    # One animated pass over every category: fills SCAN_CAT_COUNTS[] +
    # grand total (shared by the dashboard header and the category list)
    # while showing a live spinner so the scan never looks frozen.
    local cat i=1
    scan_tool_counts
    dashboard "$SCAN_INST" "$SCAN_TOTAL"

    i=1
    echo -e "\n${CYAN}SYSTEM & VM SETUP${NC}"
    _mrow() { printf "  ${GREEN}%s)${NC} %-38s ${GREEN}%s)${NC} %s\n" "$1" "$2" "$3" "$4"; }
    _mrow N "$NEWSYS_LABEL"                 M "System maintenance"
    _mrow F "Fix missing (full parity)"     G "$GUEST_LABEL"
    _mrow '=' "Fastest-mirror speedtest"      E "Enable root login (opt-in)"
    _mrow C "Docker / Podman setup"         I "Identity (new user + hostname)"
    _mrow T "My toolset (install / list)"   O "Outdated tools check"
    _mrow P "Update outdated tools"          K "Upgrade $(distro_short) (system)"
    _mrow L "Dev toolchains (pipx/Go/Rust/Nim)" V "Preview the system upgrade"
    _mrow + "Add your own tool"              J "My custom tools (list)"
    _mrow W "Finish interrupted installs ($(pending_count))" X "Move my setup (export / import)"

    echo -e "\n${CYAN}TOOL CATEGORIES${NC}"
    i=1
    for cat in "${CATEGORY_KEYS[@]}"; do
      printf "  ${GREEN}%2d)${NC} %-26s ${DIM}(%s)${NC}\n" "$i" "${CATEGORY_LABEL[$cat]}" "${SCAN_CAT_COUNTS[$((i-1))]}"
      i=$((i + 1))
    done

    echo ""
    echo -e "  ${YELLOW}A)${NC} Install EVERYTHING    ${YELLOW}S)${NC} Shell / prompt     ${YELLOW}R)${NC} Restore ~/.zshrc"
    echo -e "  ${YELLOW}U)${NC} Uninstall a tool      ${YELLOW}D)${NC} Doctor (env check)  ${YELLOW}?)${NC} Help   ${YELLOW}Q)${NC} Quit"
    echo -e "  ${DIM}Tip: type /name to search for a tool, e.g. /kerberos${NC}"
    echo ""
    echo ""
    menu_read "${CYAN}?${NC} Choice (number or letter): "

    case "$choice" in
      [Qq]|__eof__) echo "Bye."; exit 0 ;;
      [Dd]) cmd_doctor; pauseenter ;;
      '?'|[Hh]) cmd_help; pauseenter ;;
      /*) menu_search "${choice#/}"; pauseenter ;;
      [Nn]) SCAN_DIRTY=1; sys_new_vm_setup; pauseenter ;;
      [Mm]) sys_maintenance_menu ;;
      [Tt]) report_begin; sys_my_toolset; run_report; SCAN_DIRTY=1; pauseenter ;;
      [Oo]) cmd_outdated; pauseenter ;;
      [Pp]) cmd_update; pauseenter ;;
      [Kk]) cmd_upgrade; SCAN_DIRTY=1; pauseenter ;;
      [Vv]) cmd_upgrade --check; pauseenter ;;
      [Ll]) tc_status; cmd_toolchain_help; pauseenter ;;
      [Uu]) menu_uninstall; SCAN_DIRTY=1; pauseenter ;;
      '+') custom_form; pauseenter ;;
      [Ww]) cmd_retry; SCAN_DIRTY=1; pauseenter ;;
      [Xx]) move_menu; pauseenter ;;
      [Jj]) custom_list; pauseenter ;;
      [Ff]) SCAN_DIRTY=1; report_begin; sys_fix_missing; run_report; pauseenter ;;
      [Gg]) SCAN_DIRTY=1; sys_vm_guest_tools; pauseenter ;;
      [Ee]) SCAN_DIRTY=1; sys_enable_root_login; pauseenter ;;
      [Cc]) sys_install_container_engine; pauseenter ;;
      [Ii]) identity_menu ;;
      '=') sys_mirror_speedtest; pauseenter ;;
      [Ss]) cmd_shell; SCAN_DIRTY=1; pauseenter ;;
      [Rr]) cmd_shell_restore; pauseenter ;;
      [Aa])
        read -rp "$(echo -e "${CYAN}?${NC} Install EVERY tool in EVERY category? (${SCAN_INST}/${SCAN_TOTAL} already installed) This takes a while. [y/N]: ")" confirm
        [[ "$confirm" =~ ^[Yy]$ ]] && install_everything
        pauseenter
        ;;
      '') ;;
      *[!0-9]*)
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

