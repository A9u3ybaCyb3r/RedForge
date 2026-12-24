# ═════════════════════════════════════════════════════════════════
# UNFINISHED INSTALLS — retry-failed
#
# Every batch (category, toolset, install-all, newvm…) writes the tools it is about to install to
# pending.list; each one is taken off when it lands. What's left after a failure, Ctrl-C or a
# reboot is exactly what `retry-failed` installs.
# ═════════════════════════════════════════════════════════════════
PENDING_FILE="$STATE_DIR/pending.list"
pending_keys() { [ -r "$PENDING_FILE" ] && grep -xE '[a-z][a-z0-9_]*' "$PENDING_FILE"; return 0; }
pending_count() { pending_keys | grep -c .; }
_pending_write() {  # stdin: keys
  local tmp; mkdir -p "$STATE_DIR" 2>/dev/null && tmp="$(mktemp "$STATE_DIR/.pending.XXXXXX")" || return 0
  awk 'NF && !seen[$0]++' > "$tmp"
  if [ -s "$tmp" ]; then mv -f "$tmp" "$PENDING_FILE"; else rm -f "$tmp" "$PENDING_FILE"; fi
}
pending_add() {  # keys… — only those that aren't installed and can be checked
  [ "$DRY_RUN" = true ] && return 0
  local k new=()
  pipx_cache_load
  for k in "$@"; do
    [ -n "${TOOL_CHECK[$k]:-}" ] || continue
    [ "$k" = vm_guest_tools ] && [ -z "$VIRT_TYPE" ] && continue
    tool_is_installed "$k" || new+=("$k")
  done
  [ "${#new[@]}" -gt 0 ] || return 0
  { pending_keys; printf '%s\n' "${new[@]}"; } | _pending_write
}
pending_done() {  # key
  [ "$DRY_RUN" != true ] && [ -f "$PENDING_FILE" ] && grep -qx -- "$1" "$PENDING_FILE" || return 0
  pending_keys | { grep -vx -- "$1" || true; } | _pending_write
}
cmd_retry() {  # [list|clear]
  local k c keys=()
  case "${1:-}" in
    clear) if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would forget $(pending_count) unfinished tool(s)"; else rm -f "$PENDING_FILE"; info "List of unfinished installs cleared."; fi; return 0 ;;
    ""|list) ;;
    *) error "Usage: ./${APP_CMD} retry-failed [list|clear]"; return 1 ;;
  esac
  pipx_cache_load
  while IFS= read -r k; do
    if [ -z "${TOOL_NAME[$k]:-}" ] || tool_is_installed "$k"; then pending_done "$k"; else keys+=("$k"); fi
  done < <(pending_keys)
  if [ "${#keys[@]}" -eq 0 ]; then info "Nothing to retry — no unfinished installs."; return 0; fi
  step "${#keys[@]} unfinished tool(s):"
  for k in "${keys[@]}"; do c="$(tool_category "$k")"; echo -e "    ${TOOL_NAME[$k]} ${DIM}[${c}]${NC}"; done
  if [ "${1:-}" = list ]; then note "Install them with: ./${APP_CMD} retry-failed   (forget them: retry-failed clear)"; return 0; fi
  report_begin
  for k in "${keys[@]}"; do install_tool "$k"; done
  run_report
}

