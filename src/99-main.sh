# ── Dispatch ───────────────────────────────────────────────────
detect_distro
detect_virt
detect_hardware
if is_bare_metal; then NEWSYS_LABEL="New system setup (first run)"; GUEST_LABEL="Hardware setup (drivers/firmware)"
else NEWSYS_LABEL="New VM setup (first run)"; GUEST_LABEL="VM guest tools"; fi
detect_containers
trap 'ui_leave; pins_report_unverified; _sudo_cleanup; rf_log_notice; rm -f "$RF_UNVERIFIED_FILE"' EXIT
# Ctrl-C / TERM mid-install: run the same cleanup (restore cursor, drop
# the sudo keep-alive) then exit with the conventional 128+signal code.
trap 'ui_leave; _sudo_cleanup; exit 130' INT
trap 'ui_leave; _sudo_cleanup; exit 143' TERM

ARGS=()
for arg in "$@"; do
  if [ "$arg" = "--dry-run" ]; then
    DRY_RUN=true
  elif [ "$arg" = "--yes" ] || [ "$arg" = "-y" ] || [ "$arg" = "--auto" ]; then
    ASSUME_YES=true
  elif [ "$arg" = "--latest" ]; then
    PIN_MODE=latest
  elif [ "$arg" = "--strict" ]; then
    STRICT=true
  elif [ "$arg" = "--allow-unverified" ]; then
    ALLOW_UNVERIFIED=true
  elif [ "$arg" = "--plain" ]; then
    PLAIN_UI=true
  elif [ "$arg" = "--no-color" ] || [ "$arg" = "--no-anim" ]; then
    :
  else
    ARGS+=("$arg")
  fi
done
set -- "${ARGS[@]:-}"
RF_UNVERIFIED_FILE="$(mktemp)"
export PIN_MODE STRICT ALLOW_UNVERIFIED RF_UNVERIFIED_FILE

# `sudo ./redforge …` would put tools in /root and configure root's shell. Re-launch
# as the invoking user instead (sudo is used only where a step needs it). A real
# root login (no SUDO_USER) and the identity flow are left alone.
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ] && [ "${REDFORGE_REEXEC:-}" != 1 ]; then
  case "${1:-}" in
    identity|id-setup) ;;
    *)
      info "Started with sudo — re-launching as '$SUDO_USER' so tools, ~/Desktop/Tools and shell config land in their home."
      exec sudo -u "$SUDO_USER" -H env REDFORGE_REEXEC=1 "$(readlink -f "${BASH_SOURCE[0]:-$0}")" "${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}" ;;
  esac
fi

load_custom_tools
load_my_toolset

case "${1:-}" in
  menu|"") main_menu ;;
  outdated) shift; cmd_outdated "$@" ;;
  upgrade|system-upgrade|full-upgrade) shift; banner; cmd_upgrade "$@" ;;
  toolchain|toolchains|dev) shift; banner; cmd_toolchain "$@" ;;
  update) shift; cmd_update "$@" ;;
  state) shift; cmd_state "$@" ;;
  pins) shift; cmd_pins "$@" ;;
  uninstall|remove) shift; banner; cmd_uninstall "$@" ;;
  list) list_all ;;
  version|-V|--version) echo "${APP_NAME} v${VERSION}" ;;
  doctor|status) cmd_doctor ;;
  impacket) cmd_impacket "${2:-}" ;;
  search|find) shift; cmd_search "$@" ;;
  install-all)
    banner
    install_everything ;;
  install) shift; banner; cmd_install "$@" ;;
  shell)
    case "${2:-}" in
      restore) cmd_shell_restore ;;
      remove) cmd_shell_remove ;;
      __root) shift 2; cmd_shell_root "$@" ;;
      styles|themes|preview) banner; cmd_shell_styles ;;
      ""|--*) shift; cmd_shell "$@" ;;
      *)
        error "Usage: ./${APP_CMD} shell [styles|restore|remove] [--style <s>] [--theme <t>] [--preset <p>] [--extras <list>] [--also <list>] [--root|--no-root]"
        exit 1
        ;;
    esac
    ;;
  newvm|new-vm|newsystem) banner; sys_new_vm_setup ;;
  hardware|hw)    banner; sys_baremetal_setup ;;
  fix-missing)    banner; report_begin; sys_fix_missing; run_report ;;
  retry-failed|retry) shift; banner; cmd_retry "$@" ;;
  export) shift; cmd_export "$@" ;;
  import) shift; cmd_import "$@" ;;
  self-update|selfupdate) shift; cmd_self_update "$@" ;;
  my-toolset|mytoolset) shift; cmd_my_toolset "$@" ;;
  add-tool|addtool) shift; cmd_add_tool "$@" ;;
  custom|custom-tools) shift; cmd_custom "$@" ;;
  vm-tools|guest-tools) banner; sys_vm_guest_tools ;;
  fix) banner; shift; cmd_fix "$@" ;;
  mirror)         banner; sys_mirror_speedtest ;;
  enable-root)    banner; sys_enable_root_login ;;
  identity|id-setup) banner; shift; cmd_identity "$@" ;;
  terminal|term) banner; shift; cmd_terminal "$@" ;;
  wallpaper|background) banner; shift; cmd_wallpaper "$@" ;;
  container|containers|engine) banner; sys_install_container_engine "${2:-}" ;;
  maintenance|apt)
    banner
    case "${2:-all}" in
      update)              sys_apt_update ;;
      upgrade)             sys_apt_upgrade ;;
      autoremove)          sys_apt_autoremove ;;
      fixbroken|fix-broken) sys_apt_fixbroken ;;
      all|"")              sys_apt_update; sys_apt_upgrade; sys_apt_autoremove; sys_apt_fixbroken ;;
      *)
        error "Usage: ./${APP_CMD} maintenance [update|upgrade|autoremove|fixbroken|all]"
        exit 1
        ;;
    esac
    ;;
  help|-h|--help) cmd_help ;;
  *)
    error "Unknown command: $1"
    if _sg="$(suggest_command "$1")"; then
      echo -e "${DIM}Did you mean:${NC} ${GREEN}./${APP_CMD} ${_sg}${NC} ${DIM}?  (see ./${APP_CMD} --help)${NC}"
    else
      echo -e "${DIM}Run ./${APP_CMD} --help for usage.${NC}"
    fi
    exit 1
    ;;
esac

exit $?
