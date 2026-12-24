# ═════════════════════════════════════════════════════════════════
# SHELL PATH BLOCK — one managed block in ~/.zshrc and ~/.bashrc
#
# Everything RedForge needs on PATH (pipx apps, go install, Rust, Nim and
# nimble packages) plus pipx tab completion lives between two marker lines.
# Re-running rewrites only that block; the rest of the file is left alone,
# and the file is backed up (~/.zshrc.bak.<time>) before the first change,
# so './redforge shell restore' can roll it back.
# ═════════════════════════════════════════════════════════════════
RF_BLOCK_BEGIN="# >>> redforge paths >>>"
RF_BLOCK_END="# <<< redforge paths <<<"

# Print a path relative to $HOME as "$HOME/…" so the rc file stays portable.
home_rel() { case "$1" in "$HOME"/*) echo "\$HOME/${1#"$HOME"/}" ;; *) echo "$1" ;; esac; }

shell_paths_block() {
  local gb; gb="$(home_rel "$GO_BIN")"
  cat <<EOF
$RF_BLOCK_BEGIN
# Managed by RedForge ('./$APP_CMD toolchain shell'). Changes inside this block are overwritten.
_rf_add()   { case ":\$PATH:" in *":\$1:"*) ;; *) PATH="\$PATH:\$1" ;; esac; }   # after system dirs
_rf_first() { case ":\$PATH:" in *":\$1:"*) ;; *) PATH="\$1:\$PATH" ;; esac; }   # before system dirs
_rf_add   "\$HOME/.local/bin"                 # pipx apps
_rf_add   "$gb"                               # go install
_rf_first "\$HOME/.local/share/nim/current/bin"  # Nim compiler (RedForge's pinned build)
_rf_first "\$HOME/.nimble/bin"                # nimble packages
[ -f "\$HOME/.cargo/env" ] && . "\$HOME/.cargo/env"   # Rust via rustup (ahead of apt's rustc)
unset -f _rf_add _rf_first; export PATH
if command -v register-python-argcomplete >/dev/null 2>&1; then   # pipx <Tab> completion
  if [ -n "\${ZSH_VERSION:-}" ]; then
    typeset -f compdef >/dev/null 2>&1 && autoload -U bashcompinit && bashcompinit && eval "\$(register-python-argcomplete pipx)"
  elif [ -n "\${BASH_VERSION:-}" ]; then
    eval "\$(register-python-argcomplete pipx)"
  fi
fi
true   # always end with success, so 'source ~/.zshrc && …' keeps working
$RF_BLOCK_END
EOF
}

# The rc file with any old block removed and trailing blank lines dropped.
_rc_without_block() {
  awk -v b="$RF_BLOCK_BEGIN" -v e="$RF_BLOCK_END" '
    $0 == b { skip = 1; next }
    $0 == e { skip = 0; next }
    skip    { next }
    /^[[:space:]]*$/ { blank++; next }
    { for (; blank > 0; blank--) print ""; print }' "$1"
}

# shell_paths_install [quiet]  — write/refresh the block in ~/.zshrc and ~/.bashrc
_RF_PATHS_DONE=""
shell_paths_install() {
  local quiet="${1:-}" rc tmp changed=0
  # many setup steps call this; after the first call in a run it has nothing new to say
  [ -n "$_RF_PATHS_DONE" ] && [ "$quiet" != force ] && return 0
  _RF_PATHS_DONE=1
  for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
    # only touch ~/.zshrc when zsh is actually used on this machine
    [ "$rc" = "$HOME/.zshrc" ] && [ ! -f "$rc" ] && ! command -v zsh >/dev/null 2>&1 && continue
    tmp="$(mktemp)"
    { [ -f "$rc" ] && _rc_without_block "$rc"; [ -s "$rc" ] && echo ""; shell_paths_block; } > "$tmp"
    if [ -f "$rc" ] && cmp -s "$tmp" "$rc"; then
      rm -f "$tmp"; [ "$quiet" != quiet ] && skip "PATH block in ~/${rc##*/}"; continue
    fi
    if [ "$DRY_RUN" = true ]; then
      echo -e "${DIM}[dry-run]${NC} would $([ -f "$rc" ] && grep -qxF "$RF_BLOCK_BEGIN" "$rc" && echo refresh || echo add) the RedForge PATH block in ~/${rc##*/} (pipx, Go, Rust, Nim + pipx completion)"
      rm -f "$tmp"; continue
    fi
    [ -f "$rc" ] && cp -p "$rc" "${rc}.bak.$(date +%s%N)"
    cat "$tmp" > "$rc"; rm -f "$tmp"
    info "PATH block written to ~/${rc##*/} ${DIM}(backup: ~/${rc##*/}.bak.*)${NC}"
    changed=1
  done
  [ "$changed" -eq 1 ] && note "Open a new terminal (or run: source ~/.zshrc) to pick it up."
  return 0
}

shell_block_state() {  # "zsh+bash" / "zsh" / "bash" / "" — which rc files carry the block
  local s=""
  grep -qxF "$RF_BLOCK_BEGIN" "$HOME/.zshrc" 2>/dev/null && s="zsh"
  grep -qxF "$RF_BLOCK_BEGIN" "$HOME/.bashrc" 2>/dev/null && s="${s:+$s+}bash"
  echo "$s"
}

