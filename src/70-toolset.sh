# ═════════════════════════════════════════════════════════════════
# MY TOOLSET — saved list, editable without touching the script
# ═════════════════════════════════════════════════════════════════
# What people type → tool key: the key, the name (any case or punctuation: "Certipy", smb-killer.py),
# or the package/command it installs (certipy-ad), as long as only one tool matches.
resolve_tool_key() {
  local q="${1,,}" k p n hit=""
  [ -n "$q" ] || return 1
  for k in "${!TOOL_NAME[@]}"; do
    if [ "${k,,}" = "$q" ] || [ "${TOOL_NAME[$k],,}" = "$q" ]; then echo "$k"; return 0; fi
  done
  q="${q//[^a-z0-9]/}"; [ -n "$q" ] || return 1
  for k in "${!TOOL_NAME[@]}"; do
    n="${TOOL_NAME[$k],,}"
    if [ "${k//_/}" = "$q" ] || [ "${n//[^a-z0-9]/}" = "$q" ]; then [ -z "$hit" ] || return 1; hit="$k"; fi
  done
  [ -n "$hit" ] && { echo "$hit"; return 0; }
  for k in "${!TOOL_CHECK[@]}"; do
    for p in ${TOOL_CHECK[$k]}; do
      case "$p" in apt:*|pipx:*|cmd:*) ;; *) continue ;; esac
      p="${p#*:}"; p="${p,,}"
      [ "${p//[^a-z0-9]/}" = "$q" ] || continue
      [ -z "$hit" ] || [ "$hit" = "$k" ] || return 1
      hit="$k"
    done
  done
  [ -n "$hit" ] && echo "$hit"
}
tool_category() { local c; for c in "${CATEGORY_KEYS[@]}"; do [[ " ${CATEGORY_TOOLS[$c]} " == *" $1 "* ]] && { echo "$c"; return 0; }; done; return 1; }
unknown_tool() {  # what was typed — error plus the closest names
  local q="${1,,}" c k n=0
  error "Unknown ${2:-tool}: $1 — see './${APP_CMD} list'"
  note "Not in RedForge yet? Add it with: ./${APP_CMD} add-tool"
  [ "${#q}" -ge 3 ] || return 1
  for c in "${CATEGORY_KEYS[@]}"; do for k in ${CATEGORY_TOOLS[$c]}; do
    [[ "$k ${TOOL_NAME[$k],,}" == *"$q"* ]] || continue
    [ "$n" -eq 0 ] && echo -e "  ${DIM}Did you mean:${NC}"
    echo -e "    ${GREEN}${TOOL_NAME[$k]}${NC} ${DIM}(${k}, in ${c})${NC}"
    n=$((n + 1)); [ "$n" -lt 6 ] || return 1
  done; done
  return 1
}
cmd_install() {  # <category> | <category> <tool> | <tool>…
  local a k keys=() cat="" rc=0
  [ -n "${1:-}" ] || { error "Usage: ./${APP_CMD} install <tool>…  or  install <category> [tool…]"; return 1; }
  if [ -n "${CATEGORY_TOOLS[$1]:-}" ]; then
    cat="$1"; shift
    [ $# -gt 0 ] || { install_category "$cat"; return; }
  elif [ $# -eq 1 ] && ! resolve_tool_key "$1" >/dev/null; then
    unknown_tool "$1" "category or tool"; return 1
  fi
  for a in "$@"; do   # check every name before installing anything
    k="$(resolve_tool_key "$a")" || { unknown_tool "$a"; return 1; }
    if [ -n "$cat" ] && [[ " ${CATEGORY_TOOLS[$cat]} " != *" $k "* ]]; then
      error "'$a' is not a tool in category '$cat' — it's in '$(tool_category "$k")'. Just use: ./${APP_CMD} install $a"; return 1
    fi
    keys+=("$k")
  done
  pending_add "${keys[@]}"
  for k in "${keys[@]}"; do install_tool "$k" || rc=1; done
  return $rc
}
cmd_uninstall() {  # <tool> | <category> <tool>
  local k
  [ $# -eq 2 ] && [ -n "${CATEGORY_TOOLS[$1]:-}" ] && {
    k="$(resolve_tool_key "$2")" && [[ " ${CATEGORY_TOOLS[$1]} " == *" $k "* ]] || { error "'$2' is not a tool in category '$1'."; return 1; }
    uninstall_tool "$k"; return; }
  [ $# -eq 1 ] || { error "Usage: ./${APP_CMD} uninstall <tool>  (or <category> <tool>) [--yes] [--dry-run]"; return 1; }
  k="$(resolve_tool_key "$1")" || { unknown_tool "$1"; return 1; }
  uninstall_tool "$k"
}

# Overlay the saved list (if any) on the built-in default.
load_my_toolset() {
  MY_TOOLSET="$DEFAULT_MY_TOOLSET"; TOOLSET_CUSTOM=false
  [ -r "$TOOLSET_FILE" ] || return 0
  local line tok list=""
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    for tok in $line; do
      [ -n "${TOOL_NAME[$tok]:-}" ] && list+="$tok "
    done
  done < "$TOOLSET_FILE"
  MY_TOOLSET="${list% }"; TOOLSET_CUSTOM=true
}

save_my_toolset() {  # keys...
  [ "$DRY_RUN" = true ] && { info "[dry-run] would save ${#} tool(s) to $TOOLSET_FILE"; return 0; }
  mkdir -p "$STATE_DIR" || return 1
  local k
  {
    echo "# $APP_NAME — my toolset. One tool key per line; installed first by newvm / my-toolset."
    echo "# Edit with: ./${APP_CMD} my-toolset edit   (or add / remove / reset)"
    for k in "$@"; do printf '%s   # %s\n' "$k" "${TOOL_NAME[$k]:-?}"; done
  } > "$TOOLSET_FILE"
  MY_TOOLSET="$*"; TOOLSET_CUSTOM=true
}

toolset_installed_count() {
  local k n=0
  for k in $MY_TOOLSET; do [ "${TOOL_STATE[$k]:-0}" = 1 ] && n=$((n + 1)); done
  echo "$n"
}

# Plain (non-TTY) toolset subcommands: list | add | remove | reset | edit | extras | install
cmd_my_toolset() {
  local sub="${1:-}" a k x cur=() new=() found
  case "$sub" in
    list|--list|-l) sys_my_toolset_list ;;
    "") banner; report_begin; sys_my_toolset; run_report ;;
    add|remove|rm)
      shift
      [ $# -gt 0 ] || { error "Usage: ./${APP_CMD} my-toolset $sub <tool> [tool…]"; return 1; }
      read -ra cur <<<"$MY_TOOLSET"; new=("${cur[@]}")
      for a in "$@"; do
        k="$(resolve_tool_key "$a")" || { warn "Unknown tool: $a (see './${APP_CMD} search $a')"; continue; }
        found=false; for x in "${new[@]}"; do [ "$x" = "$k" ] && found=true; done
        if [ "$sub" = add ]; then
          [ "$found" = true ] && info "${TOOL_NAME[$k]} is already in your toolset." || { new+=("$k"); info "Added ${TOOL_NAME[$k]}."; }
        else
          if [ "$found" = true ]; then
            local tmp=(); for x in "${new[@]}"; do [ "$x" = "$k" ] || tmp+=("$x"); done; new=("${tmp[@]}"); info "Removed ${TOOL_NAME[$k]}."
          else info "${TOOL_NAME[$k]} isn't in your toolset."; fi
        fi
      done
      save_my_toolset "${new[@]}"
      info "Toolset now has ${#new[@]} tool(s). Install with: ./${APP_CMD} my-toolset" ;;
    reset)
      rm -f "$TOOLSET_FILE"; load_my_toolset
      info "Toolset reset to the built-in default ($(wc -w <<<"$MY_TOOLSET") tools)." ;;
    edit)
      if ui_interactive; then toolset_edit_ui
      else error "Editing needs an interactive terminal. Use: ./${APP_CMD} my-toolset add|remove <tool>"; return 1; fi ;;
    extras)
      if ui_interactive; then toolset_extras_ui
      else error "The engagement picker needs an interactive terminal."; return 1; fi ;;
    *) error "Usage: ./${APP_CMD} my-toolset [list|edit|add <tool>|remove <tool>|reset|extras]"; return 1 ;;
  esac
}

