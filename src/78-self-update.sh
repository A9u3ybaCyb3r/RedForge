# ═════════════════════════════════════════════════════════════════
# SELF-UPDATE — RedForge itself (tools are `update`, the OS is `upgrade`)
#
# In a git clone: fast-forward only, and never over local edits. Otherwise: download the main
# branch from GitHub, check that it parses, keep a backup, swap the files in.
# ═════════════════════════════════════════════════════════════════
RF_REPO="A9u3ybaCyb3r/RedForge"
RF_SELF="$(readlink -f "${BASH_SOURCE[0]:-$0}")"
_self_version() { sed -n 's/^VERSION="\([0-9][0-9.]*\)"$/\1/p' "$1" | head -1; }
_self_valid() { [ -s "$1" ] && head -1 "$1" | grep -q '^#!.*bash' && [ -n "$(_self_version "$1")" ] && bash -n "$1" 2>/dev/null; }
_self_ask() {
  [ "$ASSUME_YES" = true ] && return 0
  [ -t 0 ] || { warn "Not a terminal — re-run with --yes to update."; return 1; }
  local a; read -rp "$(echo -e "${CYAN}?${NC} $1 [Y/n]: ")" a || return 1
  [[ ! "$a" =~ ^[Nn]$ ]] || { note "Nothing changed."; return 1; }
}
cmd_self_update() {  # [--check]
  local check=false dir
  case "${1:-}" in "") ;; --check) check=true ;; *) error "Usage: ./${APP_CMD} self-update [--check]"; return 1 ;; esac
  dir="$(dirname "$RF_SELF")"
  section "Update RedForge"
  command -v curl >/dev/null 2>&1 || { error "curl is needed: sudo apt install -y curl"; return 1; }
  if [ -e "$dir/.git" ] && command -v git >/dev/null 2>&1; then _self_update_git "$dir" "$check"; else _self_update_download "$dir" "$check"; fi
}
_self_update_git() {
  local dir="$1" up n tmp ver
  up="$(git -C "$dir" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)" || { error "This copy is a git clone, but its branch doesn't follow a remote one. Update it with git."; return 1; }
  run_step "Checking for a new version" git -C "$dir" fetch --quiet || return 1
  n="$(git -C "$dir" rev-list --count "HEAD..$up" 2>/dev/null)"
  [ "${n:-0}" -gt 0 ] || { info "RedForge v${VERSION} is up to date."; return 0; }
  tmp="$(mktemp)"; git -C "$dir" show "$up:redforge" > "$tmp" 2>/dev/null
  if ! _self_valid "$tmp"; then rm -f "$tmp"; error "The new version doesn't look right (it doesn't parse) — not updating."; return 1; fi
  ver="$(_self_version "$tmp")"; rm -f "$tmp"
  step "v${VERSION} → v${ver}, ${n} new commit(s):"
  git -C "$dir" log --format='    %h %cs %s' -n 10 "HEAD..$up"
  [ "$check" = true ] && { note "Update with: ./${APP_CMD} self-update"; return 0; }
  if [ -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]; then
    error "You have changed files in $dir. Commit them or put them aside (git stash), then run this again — nothing was changed."; return 1
  fi
  if [ "$(git -C "$dir" rev-list --count "$up..HEAD")" -gt 0 ]; then error "Your copy has commits GitHub doesn't have. Merge them with git — nothing was changed."; return 1; fi
  [ "$DRY_RUN" = true ] && { echo -e "${DIM}[dry-run]${NC} would run: git -C $dir merge --ff-only $up"; return 0; }
  _self_ask "Update now?" || return 1
  run_step "Updating RedForge" git -C "$dir" merge --ff-only --quiet "$up" || return 1
  info "RedForge is now v${ver}."
}
_self_update_download() {
  local dir="$1" d new ver bak f files=()
  d="$(mktemp -d)" || return 1
  if ! run_step "Downloading the current version" curl -fsSL --retry 3 --max-time 300 -o "$d/rf.tgz" "${REDFORGE_UPDATE_URL:-https://codeload.github.com/${RF_REPO}/tar.gz/refs/heads/main}"; then rm -rf "$d"; return 1; fi
  mkdir "$d/new"; tar -xzf "$d/rf.tgz" -C "$d/new" --strip-components=1 --no-same-owner 2>/dev/null; new="$d/new"
  if ! _self_valid "$new/redforge" || [ -L "$new/redforge" ] || [ ! -s "$new/redforge.pins" ]; then rm -rf "$d"; error "The download doesn't look like a working RedForge — not updating."; return 1; fi
  ver="$(_self_version "$new/redforge")"
  if [ "$ver" != "$VERSION" ] && [ "$(printf '%s\n%s\n' "$ver" "$VERSION" | sort -V | tail -1)" = "$VERSION" ]; then
    rm -rf "$d"; info "Your RedForge (v${VERSION}) is newer than the one on GitHub (v${ver}) — nothing to do."; return 0; fi
  cmp -s "$new/redforge" "$RF_SELF" || files+=(redforge)
  cmp -s "$new/redforge.pins" "$dir/redforge.pins" || files+=(redforge.pins)
  [ -d "$new/assets" ] && ! diff -rq "$new/assets" "$dir/assets" >/dev/null 2>&1 && files+=(assets)
  if [ "${#files[@]}" -eq 0 ]; then rm -rf "$d"; info "RedForge v${VERSION} is up to date."; return 0; fi
  step "v${VERSION} → v${ver}   changed: ${files[*]}"
  if [ "$check" = true ]; then rm -rf "$d"; note "Update with: ./${APP_CMD} self-update"; return 0; fi
  if [ "$DRY_RUN" = true ]; then rm -rf "$d"; echo -e "${DIM}[dry-run]${NC} would replace them in $dir (backup first)"; return 0; fi
  [ -w "$dir" ] || { rm -rf "$d"; error "Can't write to $dir."; return 1; }
  _self_ask "Update now? Your settings and custom tools aren't touched." || { rm -rf "$d"; return 1; }
  bak="$STATE_DIR/backup-v${VERSION}-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$bak" && cp -p "$RF_SELF" "$bak/redforge" && { [ ! -f "$dir/redforge.pins" ] || cp -p "$dir/redforge.pins" "$bak/"; } || { rm -rf "$d"; error "Backup failed — nothing changed."; return 1; }
  # pins first, script last: each is swapped in with a rename, so this running copy isn't disturbed
  if [ -d "$new/assets" ]; then mkdir -p "$dir/assets" && cp -r "$new/assets/." "$dir/assets/"; fi
  for f in redforge.pins redforge; do
    local to="$dir/$f"; [ "$f" = redforge ] && to="$RF_SELF"
    if ! { cp "$new/$f" "$to.new" && { [ "$f" != redforge ] || chmod 755 "$to.new"; } && mv -f "$to.new" "$to"; }; then
      rm -f "$to.new"; cp -p "$bak/redforge.pins" "$dir/redforge.pins" 2>/dev/null
      rm -rf "$d"; error "Couldn't replace $to. The previous version is in $bak"; return 1
    fi
  done
  rm -rf "$d"
  info "RedForge is now v${ver}. The previous version is in ${bak/#$HOME/\~}"
}

