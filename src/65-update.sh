# ═════════════════════════════════════════════════════════════════
# UPDATE — bring outdated tools up to date, per install method
#   apt   → one `apt-get install --only-upgrade` for all of them
#   pipx  → `pipx upgrade` (PyPI) · reinstall at the pinned commit (git installs)
#   git   → fetch + check out the pinned commit (upstream HEAD with --latest)
#   go    → `go install` at the pinned version (latest with --latest)
# Binaries, single scripts and containers aren't version-tracked, so they're
# left alone. Every update is re-checked afterwards and the state file refreshed.
# ═════════════════════════════════════════════════════════════════
UPD_ROWS=()   # "key<TAB>method<TAB>installed<TAB>available"
UPD_UNTRACKED=0; UPD_UNKNOWN=0; UPD_CURRENT=0

# update_scan <keys…> — fills UPD_ROWS with the outdated ones (spinner on a TTY)
update_scan() {
  local k i=0 line st m inst avail frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
  UPD_ROWS=(); UPD_UNTRACKED=0; UPD_UNKNOWN=0; UPD_CURRENT=0
  for k in "$@"; do
    i=$((i + 1))
    [ -t 1 ] && printf "\r${CYAN}%s${NC} [%d/%d] %-32.32s" "${frames:$((i % ${#frames})):1}" "$i" "$#" "${TOOL_NAME[$k]}"
    line="$(outdated_check "$k")" || continue
    IFS=$'\t' read -r st m inst avail <<<"$line"
    case "$st" in
      outdated)  UPD_ROWS+=("$(printf '%s\t%s\t%s\t%s' "$k" "$m" "$inst" "$avail")") ;;
      untracked) UPD_UNTRACKED=$((UPD_UNTRACKED + 1)) ;;
      unknown)   UPD_UNKNOWN=$((UPD_UNKNOWN + 1)) ;;
      *)         UPD_CURRENT=$((UPD_CURRENT + 1)) ;;
    esac
  done
  [ -t 1 ] && printf "\r%*s\r" 60 ''
  return 0
}

# Update one non-apt tool. Returns non-zero when it couldn't even try.
update_tool() {
  local key="$1" name="${TOOL_NAME[$1]}" out m r target url avail src p v mod
  out="$(state_probe "$key")" || { warn "$name isn't installed."; return 1; }
  IFS=$'\t' read -r m r target <<<"$out"
  pins_load
  case "$m" in
    pipx)
      _pipx_load; src="${_PIPX_SRC[$(_pipx_norm "$target")]:--}"
      if [[ "$src" == git+* ]]; then
        url="${src#git+}"; [[ "$url" =~ ^(.+)@[0-9a-f]{7,40}$ ]] && url="${BASH_REMATCH[1]}"
        dry_or_run "Updating $name (pipx, reinstall from git)" pipx install --force "$(rf_git_spec "$url")"
      else
        dry_or_run "Updating $name (pipx upgrade)" pipx upgrade "$target"
      fi ;;
    git)
      url="$(git -C "$target" remote get-url origin 2>/dev/null)"
      if [ -n "$(git -C "$target" status --porcelain 2>/dev/null)" ]; then
        warn "$name: local changes in $target — not touching it. Commit/stash them, then re-run."; return 1
      fi
      if [ "$PIN_MODE" != latest ] && [ -n "${PIN_GIT[$(_pin_norm "$url")]:-}" ]; then avail="${PIN_GIT[$(_pin_norm "$url")]}"
      else avail="$(_git_upstream "$url")"; fi
      [ -n "$avail" ] || { warn "$name: couldn't resolve the target commit (offline?)."; return 1; }
      dry_or_run "Fetching $name @ ${avail:0:8}" git -C "$target" fetch --quiet origin "$avail" || return 1
      dry_or_run "Checking out $name @ ${avail:0:8}" git -C "$target" checkout --quiet --detach "$avail" || return 1
      if [ -x "$target/.venv/bin/pip" ] && [ -f "$target/requirements.txt" ]; then
        dry_or_run "Refreshing $name requirements" "$target/.venv/bin/pip" install -q -r "$target/requirements.txt"
      fi ;;
    go)
      IFS=$'\t' read -r p v mod <<<"$(_go_info "$target")"
      [ "$p" != "-" ] || { warn "$name: can't read its Go module info."; return 1; }
      check_tool go golang-go
      dry_or_run "Updating $name (go install)" go install "$(rf_go_spec "$p")" ;;
    *) info "$name isn't version-tracked — skipping."; return 1 ;;
  esac
}

# update_apply <keys…> — update the given outdated tools and report what landed.
update_apply() {
  local k out m r target apt_keys=() apt_pkgs=() other=() ok=() bad=() line st
  for k in "$@"; do
    out="$(state_probe "$k")" || continue
    IFS=$'\t' read -r m r target <<<"$out"
    if [ "$m" = apt ]; then apt_keys+=("$k"); apt_pkgs+=("$target"); else other+=("$k"); fi
  done
  if [ "${#apt_pkgs[@]}" -gt 0 ]; then
    ensure_sudo
    step "Upgrading ${#apt_pkgs[@]} apt package(s)"
    dry_or_run "apt upgrade: ${apt_pkgs[*]}" sudo apt-get install --only-upgrade -y -qq "${apt_pkgs[@]}"
  fi
  for k in "${other[@]}"; do
    step "Updating ${TOOL_NAME[$k]}"
    update_tool "$k"
  done
  pipx_cache_clear
  for k in "${apt_keys[@]}" "${other[@]}"; do
    [ -n "$k" ] || continue
    if [ "$DRY_RUN" = true ]; then ok+=("${TOOL_NAME[$k]}"); continue; fi
    line="$(outdated_check "$k")"; st="${line%%$'\t'*}"
    if [ "$st" = current ]; then ok+=("${TOOL_NAME[$k]}"); state_record "$k"; else bad+=("${TOOL_NAME[$k]}"); fi
  done
  echo ""
  echo -e "${CYAN}────────────────────────────────────────────────────${NC}"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${CYAN}Dry-run summary${NC}  ${DIM}(nothing was changed)${NC}\n  ${GREEN}▸ Would update:${NC} ${#ok[@]}"
  else
    echo -e "${CYAN}Update summary${NC}\n  ${GREEN}✓ Updated:${NC} ${#ok[@]}\n  ${RED}✗ Still outdated / failed:${NC} ${#bad[@]}"
    for k in "${bad[@]}"; do echo -e "      ${RED}•${NC} $k"; done
    [ "${#bad[@]}" -gt 0 ] && echo -e "  ${DIM}Scroll up for the captured output; re-running retries only what's left. Check the log path below.${NC}"
  fi
  echo -e "${CYAN}────────────────────────────────────────────────────${NC}"
  SCAN_DIRTY=1
  [ "${#bad[@]}" -eq 0 ]
}

_update_resolve_keys() {  # targets… → UPD_KEYS (installed/tracked tools only)
  UPD_KEYS=()
  local t k cat
  if [ $# -eq 0 ]; then
    for cat in "${CATEGORY_KEYS[@]}"; do for k in ${CATEGORY_TOOLS[$cat]}; do [ -n "${ST_METHOD[$k]:-}" ] && UPD_KEYS+=("$k"); done; done
    return 0
  fi
  for t in "$@"; do
    if [ -n "${CATEGORY_TOOLS[$t]:-}" ]; then
      for k in ${CATEGORY_TOOLS[$t]}; do [ -n "${ST_METHOD[$k]:-}" ] && UPD_KEYS+=("$k"); done
    elif k="$(resolve_tool_key "$t")"; then
      [ -n "${ST_METHOD[$k]:-}" ] && UPD_KEYS+=("$k") || warn "${TOOL_NAME[$k]} isn't installed — skipping."
    else error "Unknown category or tool: $t"; return 1; fi
  done
  return 0
}

_update_summary_line() {
  echo -e "  ${DIM}${UPD_CURRENT} already current · ${UPD_UNKNOWN} couldn't be checked · ${UPD_UNTRACKED} not version-tracked (binaries/scripts/containers)${NC}"
}

cmd_update() {
  local targets=() refresh=true a r k m inst avail rc=0 reply
  for a in "$@"; do case "$a" in --no-refresh) refresh=false ;; --all|-a) ;; *) targets+=("$a") ;; esac; done
  banner
  state_sync; state_load
  _update_resolve_keys "${targets[@]}" || return 1
  [ "${#UPD_KEYS[@]}" -gt 0 ] || { warn "No installed tools to update."; return 0; }
  if [ "$refresh" = true ]; then
    for k in "${UPD_KEYS[@]}"; do [ "${ST_METHOD[$k]}" = apt ] && { step "Refreshing apt package lists (skip with --no-refresh)"; sys_apt_update; break; }; done
  fi
  step "Checking ${#UPD_KEYS[@]} tool(s) — mode: $([ "$PIN_MODE" = latest ] && echo 'latest upstream' || echo 'pinned versions (redforge.pins)')"
  update_scan "${UPD_KEYS[@]}"
  if [ "${#UPD_ROWS[@]}" -eq 0 ]; then info "Everything is up to date."; _update_summary_line; return 0; fi

  echo -e "\n  ${BOLD}${#UPD_ROWS[@]} tool(s) to update${NC}\n"
  for r in "${UPD_ROWS[@]}"; do
    IFS=$'\t' read -r k m inst avail <<<"$r"
    printf "  ${YELLOW}↑${NC} %-30s %-7s %-20s → %s\n" "${TOOL_NAME[$k]}" "$m" "$(_short_ref "$inst")" "$(_short_ref "$avail")"
  done
  echo ""; _update_summary_line; echo ""
  if [ "$DRY_RUN" != true ] && [ "$ASSUME_YES" != true ]; then
    if [ -t 0 ]; then
      read -rp "$(echo -e "${CYAN}?${NC} Update these ${#UPD_ROWS[@]} tool(s) now? [Y/n]: ")" reply
      [[ "$reply" =~ ^[Nn]$ ]] && { warn "Cancelled."; return 0; }
    else
      warn "Not a terminal — re-run with --yes to apply these updates."; return 1
    fi
  fi
  local keys=(); for r in "${UPD_ROWS[@]}"; do keys+=("${r%%$'\t'*}"); done
  update_apply "${keys[@]}" || rc=1
  pins_report_unverified
  [ -n "$RF_LOG" ] && info "Full log: $RF_LOG"
  return $rc
}

# Menu version: scan, then a checklist (everything ticked) to choose what to update.
update_menu_ui() {
  local k i r m inst avail picks=() rc
  clear 2>/dev/null || true; banner
  state_sync; state_load
  _update_resolve_keys || return 0
  step "Refreshing apt package lists"; sys_apt_update
  step "Checking ${#UPD_KEYS[@]} tool(s)"
  update_scan "${UPD_KEYS[@]}"
  if [ "${#UPD_ROWS[@]}" -eq 0 ]; then info "Everything is up to date."; _update_summary_line; pauseenter; return 0; fi
  ui_reset
  UI_TITLE="${#UPD_ROWS[@]} tool(s) can be updated"
  for r in "${UPD_ROWS[@]}"; do
    IFS=$'\t' read -r k m inst avail <<<"$r"
    ui_item "${TOOL_NAME[$k]}" "$k" "${m}: $(_short_ref "$inst") → $(_short_ref "$avail")" "→ $(_short_ref "$avail")" "$YELLOW" 1 0
  done
  UI_MODE=multi
  UI_HINT="↑↓ move · space tick · a all · n none · enter update ticked · esc cancel"
  ui_run
  [ "$UI_RET" = enter ] || return 1   # Esc: straight back to the menu, no "press Enter"
  for ((i = 0; i < UI_N; i++)); do [ "${UI_SEL[$i]}" = 1 ] && picks+=("${UI_VAL[$i]}"); done
  [ "${#picks[@]}" -gt 0 ] || { info "Nothing ticked."; pauseenter; return 0; }
  clear 2>/dev/null || true
  update_apply "${picks[@]}"
  [ -n "$RF_LOG" ] && info "Full log: $RF_LOG"
  pauseenter
}

