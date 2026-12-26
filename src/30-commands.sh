# ═════════════════════════════════════════════════════════════════
# MENU / DISPATCH
# ═════════════════════════════════════════════════════════════════

cmd_help() {
  banner
  cat << EOF
${BOLD}USAGE${NC}   ./${APP_CMD} [command] [options]

${CYAN}GET STARTED${NC}
  (no command) / menu         Interactive menu — just run it
  doctor                      Check distro (Kali/Parrot), Docker/Podman, key dependencies
  version                     Print the version
  list                        List all categories and tools with install status
  search <term>               Find a tool by name or description
  outdated [--all] [target]   Check installed tools against apt / PyPI / git pins / Go (read-only); target = category or tool
  update [target…]            Update outdated tools (apt, pipx, git clones, Go) after showing the plan; --no-refresh skips apt update; --latest ignores pins
  state [list|sync|path|reset]  Show the install state file (~/.config/redforge/installed.tsv)
  impacket [repair]           Show installed Impacket versions (stable + latest) and newest on PyPI; repair reinstalls the distro build

${CYAN}KEEP CURRENT${NC}
  upgrade [--check]           Upgrade Kali/Parrot: preflight → apt update → plan (removals, kernel, Python) → ask →
                              full-upgrade → autoremove/autoclean → headers → pipx repair → reboot check
                              --check previews only · --no-refresh skips apt update · --yes for unattended runs

${CYAN}DEV TOOLCHAINS${NC}
  toolchain [status]          pipx, Go, Rust and Nim: versions, health, shell PATH
  toolchain all               Set up all of them (Rust with the Windows target, Nim with both package sets)
  toolchain pipx [setup|upgrade|repair|install <app>]
  toolchain rust [setup|windows|update|verify]
  toolchain nim  [setup|windows|linux|add <pkg>|update|verify]
  toolchain shell             Put pipx, Go, Rust and Nim on PATH in ~/.zshrc and ~/.bashrc (one managed block)

${CYAN}INSTALL${NC}
  install <category>          Install every tool in a category
  install <tool>…             Install one or more tools by name, e.g. install nmap gobuster
                              (install <category> <tool> works too)
  install-all                 Install everything
  retry-failed [list|clear]   Install what the last runs didn't finish (failed, or cut short by Ctrl-C)
  export [file]               Save custom tools, toolset, shell settings and the list of installed tools in one file
  import <file> [--install]   Load that file on another machine (--install: also set up the shell and install the tools)
  self-update [--check]       Update RedForge itself from GitHub (tools: update · system: upgrade)
  add-tool                    Add your own tool: asks for its name and install command, then it works like a built-in one
                              Without questions: add-tool --name N --cmd "sudo apt install -y x" --category recon --yes
  custom [list|edit <t>|remove <t>|path]
                              Your own tools (kept in ~/.config/redforge/custom-tools.conf — copy it to a new VM)
  pins [list|check|update]    Show / verify / refresh the pinned download checksums (redforge.pins)
  uninstall <tool>            Remove an installed tool (apt/pipx/git clone/binaries) — asks first; --yes skips the prompt

${CYAN}SHELL${NC}
  shell                       Pick a prompt style + color theme with a live preview, plus extras
                              (zsh, autosuggestions, syntax highlighting, fzf and history always)
  shell styles                Show every prompt style and color theme, rendered
  shell --style S --theme T --extras a,b
                              Same without the picker. Styles: classic exegol hud minimal powerline report starship
                              Themes: kali-red matrix red-team blue-team purple-team cyberpunk blood ghost dracula tokyo-night
                              Starship: --theme <theme> (RedForge colors) or --preset tokyo-night|gruvbox-rainbow|...
                              --colors frame=33,user=#ff8800: your own theme, on top of the one in use (saved as 'custom')
                                Parts: frame user host path accent skull error block blocktext block2
                              --show client,target,vpn,git,venv,took,exit,clock: what the prompt shows (or none, default)
                                vpn turns into a red 'vpn down' when it drops; 'vpnok' clears that
                              Extras: helpers zoxide eza atuin engage safehist compact toolcolors (or none)
                              engage: 'engage <client>' sets folder, target and domain, and can record terminals
                              compact: old prompts shrink to one short line (zsh)
                              toolcolors: ls, fzf and bat in your theme's colors
                              safehist: commands with passwords, hashes or tokens stay out of the history file
                              --also bash,tmux,pwsh: the same look there too (or none)
                              --root: the same look for root's shell (sudo -s), with a red user
  shell restore               Roll ~/.zshrc back to a backup taken before 'shell'
  shell remove                Take RedForge's prompt, history settings and extras out; keep the rest of ~/.zshrc

${CYAN}SYSTEM & VM SETUP${NC}
  newvm                       First-run: fix-missing + personal toolset + guest tools (+ optional root login)
  fix-missing                 Full-parity fixes (headers, tools, rockyou, go/pipx, grub, sources, smb, binfmt)
  my-toolset                  Install your personal toolset (also offered inside newvm)
  my-toolset list             Show your toolset's tools + install status, without installing anything
  my-toolset edit             Pick your toolset with arrow keys + space (saved to ~/.config/redforge/toolset.conf)
  my-toolset add|remove <t>   Add or remove tools without the picker
  my-toolset extras           Install your toolset first, then pick extra tools for this engagement
  my-toolset reset            Go back to the built-in default toolset
  maintenance [sub]           update | upgrade | autoremove | fixbroken | all (default: all)
  fix <item>                  history | signkey | timezone | keyboard | upgrade | headers | vm | hardware | brokenxfce | peas | vscode | grub
  vm-tools                    Platform setup: guest additions on a VM, drivers/firmware on bare metal
  hardware                    Bare-metal hardware setup (microcode, firmware, GPU/Wi-Fi drivers, laptop)
  identity [stage]            New sudo user instead of kali/parrot + custom hostname (init | rename | cleanup | username | hostname | fix-paths | status)
  terminal [theme|black|kali|<theme>] [--transparency 0-100]
                              QTerminal background: a tint of your shell theme (default), pure black, or Kali's
                              see-through default (kali). Transparency 0 = solid
  wallpaper [image|restore]   Desktop wallpaper + login/lock screen background (default: the image in
                              assets/wallpapers). Only one of them: --desktop-only or --login-only
  container [docker|podman|both]  Install a container engine (Docker and/or Podman) + compose
  mirror                      Fastest-Kali-mirror speedtest, then rewrite sources.list (on confirm)
  enable-root                 Opt-in, gated root-login enable (interactive only)

${CYAN}OPTIONS${NC}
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

${CYAN}MENU SHORTCUTS${NC}
  Arrow keys + Enter · space ticks tools · /term search · Esc back/quit  (--plain = numbered menus with letters)

${CYAN}EXAMPLES${NC}
  ./${APP_CMD} search kerberos
  ./${APP_CMD} install ad impacket
  ./${APP_CMD} --dry-run install-all

${CYAN}CATEGORIES${NC}
EOF
  for cat in "${CATEGORY_KEYS[@]}"; do
    printf "  %-12s %s\n" "$cat" "${CATEGORY_LABEL[$cat]}"
  done
  echo ""
}

# Suggest the closest known command for a typo.
suggest_command() {
  local bad="$1" c
  for c in menu list install install-all uninstall pins shell newvm outdated update state retry-failed export import self-update fix-missing my-toolset add-tool custom vm-tools mirror hardware fix identity terminal wallpaper container impacket enable-root maintenance doctor search version help; do
    if [[ "$c" == "$bad"* || "$bad" == "$c"* || "${c//-/}" == *"${bad//-/}"* ]]; then
      echo "$c"; return 0
    fi
  done
  return 1
}

list_all() {
  pipx_cache_load
  banner
  for cat in "${CATEGORY_KEYS[@]}"; do
    echo -e "${CYAN}${CATEGORY_LABEL[$cat]}${NC} (${cat})"
    for key in ${CATEGORY_TOOLS[$cat]}; do
      echo -e "  ${GREEN}${TOOL_NAME[$key]}${NC} $(tool_status_badge "$key") — ${DIM}${TOOL_DESC[$key]}${NC}"
    done
    echo ""
  done
}

_install_tool_impl() {
  pipx_cache_load
  local key="$1"
  if [ -z "${TOOL_NAME[$key]:-}" ]; then
    error "Unknown tool key: $key"
    return 1
  fi
  ensure_sudo
  if [ -z "${_LOCK_OK:-}" ]; then apt_wait_lock; _LOCK_OK=1; fi
  # Many installs fetch binaries/scripts with wget; ensure it's present
  # once per run (a silent no-op when already installed, as it is by
  # default on both Kali and Parrot) so a download never dies with a
  # bare "wget: command not found" buried inside a spinner log.
  if [ -z "${_WGET_OK:-}" ]; then
    check_tool wget wget
    _WGET_OK=1
  fi
  step "Checking ${TOOL_NAME[$key]}... $(tool_status_badge "$key")"

  # Snapshot installed-state before the run so the batch summary can
  # tell installed-now from already-there and from failed-to-land.
  local had_check=1 was_installed=0
  [ -z "${TOOL_CHECK[$key]:-}" ] && had_check=0
  [ "$had_check" -eq 1 ] && tool_is_installed "$key" && was_installed=1

  if [ -n "${CUSTOM_CMD[$key]:-}" ]; then custom_install "$key"; else "install_${key}"; fi
  local rc=$?
  pipx_cache_clear   # or the summary would judge a pipx app by the list from before the install

  [ -n "$_SUMMARY_ACTIVE" ] && summary_record "$key" "$had_check" "$was_installed" "$rc"
  return "$rc"
}

install_tool() {
  pipx_cache_clear
  _install_tool_impl "$@"
  local rc=$?
  pipx_cache_clear
  refresh_tool "$1"
  [ "$rc" -eq 0 ] && state_record "$1"
  if [ "${TOOL_STATE[$1]:-0}" = 1 ]; then pending_done "$1"; else pending_add "$1"; fi
  return $rc
}

install_category() {
  pipx_cache_load
  local cat="$1"
  if [ -z "${CATEGORY_TOOLS[$cat]:-}" ]; then
    error "Unknown category: $cat"
    return 1
  fi
  local installed total
  read -r installed total < <(category_status_counts "$cat")
  step "Installing all tools in: ${CATEGORY_LABEL[$cat]} (${installed}/${total} already installed, $((total - installed)) to install)"
  # Own the summary only when not already inside an install-everything
  # run (which aggregates one grand summary across all categories).
  local own_summary=0
  if [ -z "$_SUMMARY_ACTIVE" ]; then
    _SUMMARY_ACTIVE=1; own_summary=1; summary_reset
  fi
  # shellcheck disable=SC2086
  pending_add ${CATEGORY_TOOLS[$cat]}
  for key in ${CATEGORY_TOOLS[$cat]}; do
    install_tool "$key"
  done
  if [ "$own_summary" -eq 1 ]; then
    print_summary
    _SUMMARY_ACTIVE=""
  fi
}

install_everything() {
  pipx_cache_load
  local installed total
  read -r installed total < <(all_status_counts)
  step "Installing every tool in every category (${installed}/${total} already installed, $((total - installed)) to install) — this will take a while."
  _SUMMARY_ACTIVE=1; summary_reset
  # shellcheck disable=SC2046
  pending_add $(for cat in "${CATEGORY_KEYS[@]}"; do echo "${CATEGORY_TOOLS[$cat]}"; done)
  for cat in "${CATEGORY_KEYS[@]}"; do
    install_category "$cat"
  done
  print_summary
  _SUMMARY_ACTIVE=""
}

