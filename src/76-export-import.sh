# ═════════════════════════════════════════════════════════════════
# EXPORT / IMPORT — take your setup to another machine
#
# One .tar.gz with plain text files: custom tools, toolset, shell settings, and the list of
# installed tools. Import reads only those names, straight out of the archive (nothing is
# extracted to a path the archive chooses), and puts them through the normal parsers.
# ═════════════════════════════════════════════════════════════════
EXPORT_FILES=(custom-tools.conf toolset.conf shell.conf)
cmd_export() {  # [file]
  local out="${1:-$HOME/redforge-export-$(date +%Y%m%d).tar.gz}" d f k tmp
  [ $# -le 1 ] || { error "Usage: ./${APP_CMD} export [file.tar.gz]"; return 1; }
  [ -d "$out" ] && out="${out%/}/redforge-export-$(date +%Y%m%d).tar.gz"
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would export your custom tools, toolset, shell settings and list of installed tools to $out"; return 0; fi
  if [ -e "$out" ] && [ "$ASSUME_YES" != true ]; then error "$out already exists — choose another name, or add --yes to replace it."; return 1; fi
  d="$(mktemp -d)" || return 1
  printf 'redforge-export 1\nversion %s\ndate %s\n' "$VERSION" "$(date +%F)" > "$d/manifest"
  for f in "${EXPORT_FILES[@]}"; do [ -r "$STATE_DIR/$f" ] && cat "$STATE_DIR/$f" > "$d/$f"; done
  pipx_cache_load
  for k in "${!TOOL_CHECK[@]}"; do tool_is_installed "$k" && echo "$k"; done | sort > "$d/installed.list"
  # custom commands may contain tokens: keep the file private
  tmp="$(mktemp "${out}.XXXXXX")" && tar -C "$d" --owner=0 --group=0 --numeric-owner -czf "$tmp" . && mv -f "$tmp" "$out" \
    || { rm -rf "$d"; [ -n "$tmp" ] && rm -f "$tmp"; error "Couldn't write $out"; return 1; }
  info "Exported to $out"
  echo -e "    custom tools: ${#CUSTOM_KEYS[@]} · toolset: $([ "$TOOLSET_CUSTOM" = true ] && echo "$(wc -w <<<"$MY_TOOLSET") tools" || echo "built-in default") · shell settings: $([ -f "$d/shell.conf" ] && echo yes || echo no) · installed tools: $(wc -l < "$d/installed.list")"
  rm -rf "$d"
  note "On the other machine: ./${APP_CMD} import $(basename "$out")"
}
cmd_import() {  # <file> [--install]
  local file="" now=false a d f k n=0 real key failed="" keys=() add=() miss=() tkeys=() has_shell=false has_set=false
  local -A i_name=() i_cat=() i_desc=() i_chk=() i_cmd=()
  for a in "$@"; do case "$a" in --install) now=true ;; -*) error "Unknown option: $a"; return 1 ;; *) file="$a" ;; esac; done
  [ -n "$file" ] || { error "Usage: ./${APP_CMD} import <file.tar.gz> [--install] [--yes]"; return 1; }
  [ -r "$file" ] || { error "Can't read $file"; return 1; }
  d="$(mktemp -d)" || return 1
  for f in manifest installed.list "${EXPORT_FILES[@]}"; do
    tar -xzOf "$file" -- "./$f" 2>/dev/null | head -c 1048576 > "$d/$f"; [ -s "$d/$f" ] || rm -f "$d/$f"
  done
  if ! head -1 "$d/manifest" 2>/dev/null | grep -qx 'redforge-export 1'; then rm -rf "$d"; error "$file isn't a RedForge export."; return 1; fi
  section "Import"
  note "Made with RedForge $(sed -n 's/^version \([0-9.]*\)$/\1/p' "$d/manifest") on $(sed -n 's/^date \([0-9-]*\)$/\1/p' "$d/manifest")"

  # custom tools: run the file through the normal loader, keep the values, load ours again
  if [ -f "$d/custom-tools.conf" ]; then
    real="$CUSTOM_FILE"; chmod 600 "$d/custom-tools.conf"; CUSTOM_FILE="$d/custom-tools.conf"; load_custom_tools
    for k in "${CUSTOM_KEYS[@]}"; do
      keys+=("$k"); i_name[$k]="${TOOL_NAME[$k]}"; i_cat[$k]="${CUSTOM_CAT[$k]}"; i_desc[$k]="${CUSTOM_DESC[$k]}"; i_chk[$k]="${CUSTOM_CHECK[$k]}"; i_cmd[$k]="${CUSTOM_CMD[$k]}"
    done
    CUSTOM_FILE="$real"; load_custom_tools
    for k in "${keys[@]}"; do
      if [ -n "${CUSTOM_CMD[$k]:-}" ]; then
        [ "${CUSTOM_CMD[$k]}" = "${i_cmd[$k]}" ] || warn "${i_name[$k]}: you already have a custom tool with that name and another command — yours is kept."
      else add+=("$k"); fi
    done
  fi
  echo -e "  ${BOLD}Custom tools${NC}   ${#add[@]} new"
  for k in "${add[@]}"; do
    echo -e "    ${GREEN}${i_name[$k]}${NC} ${DIM}[${i_cat[$k]}]${NC}"; printf '%s\n' "${i_cmd[$k]}" | sed 's/^/        /'
    custom_warnings "cmd:x" "${i_cmd[$k]}"
  done
  if [ -f "$d/toolset.conf" ]; then has_set=true; echo -e "  ${BOLD}Toolset${NC}        $(grep -cE '^[a-z]' "$d/toolset.conf") tools $([ "$TOOLSET_CUSTOM" = true ] && echo "(replaces yours; the old one is kept as toolset.conf.bak)")"; fi
  if [ -f "$d/shell.conf" ]; then has_shell=true
    real="$SHELL_CONF"; SHELL_CONF="$d/shell.conf"; shell_conf_load; SHELL_CONF="$real"
    echo -e "  ${BOLD}Shell${NC}          ${PROMPT_STYLE} · ${PROMPT_THEME} · extras: ${SHELL_EXTRAS_ON:-none}"; fi
  echo -e "  ${BOLD}Was installed${NC}  $(grep -c . "$d/installed.list" 2>/dev/null || true) tools"
  if [ "$DRY_RUN" = true ]; then rm -rf "$d"; echo -e "${DIM}[dry-run]${NC} nothing was changed."; return 0; fi
  if [ "$ASSUME_YES" != true ]; then
    [ -t 0 ] || { rm -rf "$d"; warn "Not a terminal — re-run with --yes to import this."; return 1; }
    read -rp "$(echo -e "${CYAN}?${NC} Import this? Custom commands run as shown when you install them. [y/N]: ")" a
    [[ "$a" =~ ^[Yy]$ ]] || { rm -rf "$d"; note "Nothing changed."; return 0; }
  fi
  for k in "${add[@]}"; do
    custom_write "$k" "${i_name[$k]}" "${i_cat[$k]}" "${i_desc[$k]}" "${i_chk[$k]}" "${i_cmd[$k]}" && n=$((n + 1)) || failed=1
  done
  load_custom_tools
  if [ "$has_set" = true ]; then
    while read -r key _; do
      [[ "$key" =~ ^[a-z][a-z0-9_]*$ ]] || continue
      if [ -n "${TOOL_NAME[$key]:-}" ]; then tkeys+=("$key"); else warn "Toolset: '$key' isn't in this RedForge — left out."; fi
    done < "$d/toolset.conf"
    [ -f "$TOOLSET_FILE" ] && cp -p "$TOOLSET_FILE" "$TOOLSET_FILE.bak"
    save_my_toolset "${tkeys[@]}" || failed=1
  fi
  [ "$has_shell" = true ] && shell_conf_save
  pipx_cache_load
  while IFS= read -r key; do
    [[ "$key" =~ ^[a-z][a-z0-9_]*$ ]] && [ -n "${TOOL_NAME[$key]:-}" ] && ! tool_is_installed "$key" && miss+=("$key")
  done < <(cat "$d/installed.list" 2>/dev/null)
  rm -rf "$d"
  [ -z "$failed" ] || { error "Some settings couldn't be saved to $STATE_DIR"; return 1; }
  info "Imported: ${n} custom tool(s)$([ "$has_set" = true ] && echo ", toolset")$([ "$has_shell" = true ] && echo ", shell settings")."
  SCAN_DIRTY=1
  if [ "$has_shell" = true ]; then
    a=n; if [ "$now" = true ]; then a=y; elif [ -t 0 ] && [ "$ASSUME_YES" != true ]; then read -rp "$(echo -e "${CYAN}?${NC} Set up the shell with those settings now? [Y/n]: ")" a; fi
    if [[ "$a" =~ ^[Nn]$ ]]; then note "Set up the shell later with: ./${APP_CMD} shell"
    else
      local sf=(--style "$PROMPT_STYLE" --theme "$PROMPT_THEME" --extras "${SHELL_EXTRAS_ON:-none}")
      [ -n "$PROMPT_SHOW" ] && sf+=(--show "$PROMPT_SHOW")
      [ "$SHELL_ALSO_SET" = true ] && sf+=(--also "${SHELL_ALSO:-none}")
      [ "$PROMPT_STYLE" = starship ] && sf+=(--preset "$STARSHIP_PRESET")
      cmd_shell "${sf[@]// /,}"
    fi
  fi
  if [ "${#miss[@]}" -gt 0 ]; then
    a=n; if [ "$now" = true ]; then a=y; elif [ -t 0 ] && [ "$ASSUME_YES" != true ]; then read -rp "$(echo -e "${CYAN}?${NC} Install the ${#miss[@]} tools the other machine had and this one doesn't? [y/N]: ")" a; fi
    pending_add "${miss[@]}"
    if [[ "$a" =~ ^[Yy]$ ]]; then report_begin; for k in "${miss[@]}"; do install_tool "$k"; done; run_report
    else note "${#miss[@]} tools from the other machine aren't here yet. Install them with: ./${APP_CMD} retry-failed"; fi
  fi
}

