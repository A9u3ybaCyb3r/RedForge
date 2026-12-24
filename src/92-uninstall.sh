# ── Uninstall ───────────────────────────────────────────────────
# Reverses an install by reading the tool's TOOL_CHECK spec, so it only
# touches what the check says is there:
#   apt:<pkg>   → apt-get remove (never purge/autoremove). A dry simulation
#                 runs first; if it would drag out kali-*/parrot-* metapackages
#                 or more than 8 packages, that step is skipped, not forced.
#   pipx:<name> → pipx uninstall
#   file:<path> → rm, but ONLY inside $TOOLS_DIR, ~/.local, ~/go/bin,
#                 ~/.cargo/bin or /usr/local/bin ('/.git' targets remove the
#                 clone's folder). Anything else is reported, never deleted.
#   cmd:<bin>   → removes the binary if it's a user-installed one (go/cargo/
#                 ~/.local); if a distro package owns it, that package.
# Symlinks that pointed into a removed folder are cleaned up too.
ASSUME_YES=false

_uninst_path_ok() {
  local p; p="$(realpath -m -- "$1" 2>/dev/null)" || return 1
  case "$p" in
    "$TOOLS_DIR"/windows-bins|"$TOOLS_DIR"/windows-scripts|"$TOOLS_DIR"/shells) return 1 ;;
    "$TOOLS_DIR"/?*|"$HOME"/.local/bin/?*|"$HOME"/.local/share/?*|"$HOME"/go/bin/?*|"$GO_BIN"/?*|"$HOME"/.cargo/bin/?*|/usr/local/bin/?*) return 0 ;;
  esac
  return 1
}

# Echoes one "kind|target" line per thing that would be removed.
_uninst_plan() {
  local key="$1" part kind val p owner seen=" "
  _add() { [[ "$seen" == *" $1|$2 "* ]] || { seen+="$1|$2 "; echo "$1|$2"; }; }
  if [ "$key" = "bloodhound" ]; then
    is_installed_apt bloodhound && _add apt bloodhound
    if [ -f "$TOOLS_DIR/bloodhound-ce/docker-compose.yml" ]; then
      _add compose-down "$TOOLS_DIR/bloodhound-ce"; _add rm "$TOOLS_DIR/bloodhound-ce"
    fi
    return 0
  fi
  for part in ${TOOL_CHECK[$key]:-}; do
    kind="${part%%:*}"; val="${part#*:}"
    case "$kind" in
      apt)  is_installed_apt "$val" && _add apt "$val" ;;
      pipx) is_installed_pipx "$val" && _add pipx "$val" ;;
      file)
        [ -e "$val" ] || continue
        [[ "$val" == */.git ]] && val="${val%/.git}"
        if _uninst_path_ok "$val"; then _add rm "$val"; else _add manual "$val"; fi ;;
      cmd)
        p="$(command -v "$val" 2>/dev/null)" || continue
        [ -n "$p" ] || continue
        p="$(readlink -f "$p" 2>/dev/null || echo "$p")"
        if [[ "$p" == "$HOME"/.local/share/pipx/venvs/*/* ]]; then
          owner="${p#"$HOME"/.local/share/pipx/venvs/}"; _add pipx "${owner%%/*}"
        elif _uninst_path_ok "$p"; then _add rm "$p"
        elif owner="$(dpkg -S "$p" 2>/dev/null | head -1 | cut -d: -f1)" && [ -n "$owner" ]; then _add apt "$owner"
        else _add manual "$p"; fi ;;
      func) [ "$val" = check_installed_vm_guest_tools ] && _add manual "VM guest tools are tied to the hypervisor — remove them via your VM tools docs" ;;
    esac
  done
}

_uninst_rm() {
  local target="$1" l t sudo_cmd=""
  _uninst_path_ok "$target" || { warn "Refusing to delete outside the tool folders: $target"; return 1; }
  [[ "$(realpath -m -- "$target")" == /usr/local/bin/* ]] && sudo_cmd="sudo"
  # symlinks that point into what we're about to remove
  if [ "$DRY_RUN" != true ]; then
    for l in "$HOME/.local/bin"/* /usr/local/bin/* "$GO_BIN"/*; do
      [ -L "$l" ] || continue
      t="$(readlink -f "$l" 2>/dev/null)"
      case "$t" in "$(realpath -m -- "$target")"|"$(realpath -m -- "$target")"/*) 
        if [[ "$l" == /usr/local/bin/* ]]; then sudo rm -f -- "$l"; else rm -f -- "$l"; fi
        info "Removed symlink $l" ;;
      esac
    done
  fi
  dry_or_run "Removing $target" $sudo_cmd rm -rf -- "$target"
}

_uninstall_tool_impl() {
  local key="$1" name="${TOOL_NAME[$1]:-$1}" plan line kind target sim n bad other failed=0
  if [ -z "${TOOL_NAME[$key]:-}" ]; then error "Unknown tool: $key"; return 1; fi
  if [ -z "${TOOL_CHECK[$key]:-}" ]; then warn "$name is an action, not an install — nothing to uninstall."; return 0; fi
  if ! tool_is_installed "$key"; then info "$name isn't installed — nothing to do."; return 0; fi
  plan="$(_uninst_plan "$key")"
  if [ -z "$plan" ]; then warn "$name is detected as installed but I can't tell what put it there."; return 1; fi

  step "Uninstall $name — plan:"
  while IFS='|' read -r kind target; do
    case "$kind" in
      apt)          echo -e "    ${YELLOW}apt remove${NC}   $target" ;;
      pipx)         echo -e "    ${YELLOW}pipx remove${NC}  $target" ;;
      rm)           echo -e "    ${YELLOW}delete${NC}       $target" ;;
      compose-down) echo -e "    ${YELLOW}stop stack${NC}   $target (containers stopped; volumes kept)" ;;
      manual)       echo -e "    ${DIM}manual        $target (not touched)${NC}" ;;
    esac
  done <<<"$plan"

  if [ "$DRY_RUN" != true ] && [ "$ASSUME_YES" != true ]; then
    if [ ! -t 0 ]; then warn "Not interactive — re-run with --yes to confirm."; return 1; fi
    read -rp "$(echo -e "${CYAN}?${NC} Remove ${name}? [y/N]: ")" a
    [[ "$a" =~ ^[Yy]$ ]] || { warn "Cancelled."; return 0; }
  fi
  grep -q '^apt|' <<<"$plan" && [ "$DRY_RUN" != true ] && ensure_sudo

  while IFS='|' read -r kind target; do
    case "$kind" in
      apt)
        sim="$(apt-get -s remove "$target" 2>/dev/null | grep '^Remv' | awk '{print $2}')"
        n="$(grep -c . <<<"$sim")"
        bad="$(grep -E '^(kali|parrot)-' <<<"$sim" | tr '\n' ' ')"
        # only the package itself and its same-family parts (remmina-plugin-*) may go with it
        other="$(grep -vE "^${target%%-*}(-|$)" <<<"$sim" | tr '\n' ' ')"
        if [ -n "$bad" ] || [ "$n" -gt 8 ] || [ -n "${other// /}" ]; then
          warn "Skipping apt remove of $target — it would also remove ${other:-$n package(s)}${bad:+ and metapackage(s): $bad}."
          echo -e "      ${DIM}↳ review with: apt-get -s remove $target${NC}"
        else
          [ "$n" -gt 1 ] && info "Also removed with it: $(grep -vx "$target" <<<"$sim" | tr '\n' ' ')"
          dry_or_run "Removing $target (apt)" sudo apt-get remove -y -qq "$target" || failed=1
        fi ;;
      pipx) dry_or_run "Removing $target (pipx)" pipx uninstall "$target" || failed=1 ;;
      compose-down)
        if choose_container_engine; then
          dry_or_run "Stopping BloodHound CE stack" bash -c "cd '$target' && ${_bh_compose} down" || failed=1
        else warn "No container engine — stop the BloodHound CE containers yourself."; fi ;;
      rm) _uninst_rm "$target" || failed=1 ;;
    esac
  done <<<"$plan"

  [ "$DRY_RUN" = true ] && return 0
  refresh_tool "$key"
  if [ "$failed" -eq 1 ]; then
    error "$name: uninstall incomplete — a removal step failed (output above, and in the run log)."
    return 1
  fi
  if tool_is_installed "$key"; then
    warn "$name is still detected — part of it (shown as 'manual' above) wasn't removed."
    return 1
  fi
  info "$name uninstalled."
}

