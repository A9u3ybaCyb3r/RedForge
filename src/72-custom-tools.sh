# ═════════════════════════════════════════════════════════════════
# CUSTOM TOOLS — your own tools, added without touching this script
#
# ~/.config/redforge/custom-tools.conf holds one block per tool. It is parsed as data (never
# sourced) and overlaid on the built-in tables at startup, so custom tools show up in their
# category, install-all, my-toolset, search, state, update and uninstall like any other tool:
#   [gobuster]
#   name = Gobuster
#   category = recon
#   description = Directory/DNS brute-forcer
#   check = apt:gobuster                     (same format as TOOL_CHECK: apt: pipx: cmd: file:)
#   install = sudo apt install -y gobuster   (repeat the line for more commands; run in order)
# Built-in tools are pinned and checksummed; these run exactly what you typed.
# ═════════════════════════════════════════════════════════════════
CUSTOM_FILE="$STATE_DIR/custom-tools.conf"
declare -A CUSTOM_CMD=() CUSTOM_DESC=() CUSTOM_CAT=() CUSTOM_CHECK=()
CUSTOM_KEYS=(); CUSTOM_BAD=(); CUSTOM_ANS=""

_custom_trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }
_custom_key() {  # display name → key (gobuster, my_tool); empty if nothing usable is left
  local k; k="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/_/g; s/^_+//; s/_+$//')"
  case "$k" in [0-9]*) k="t_$k" ;; esac
  printf '%s' "$k"
}
_custom_name_ok() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._+\(\)/-]{0,39}$ ]]; }
_custom_check_ok() {
  local p n=0 parts; read -ra parts <<<"$1"
  for p in "${parts[@]}"; do
    [[ "$p" =~ ^(apt|pipx|cmd):[A-Za-z0-9_.+@-]+$ || "$p" =~ ^file:(~|/)[A-Za-z0-9_.+@/~-]*[A-Za-z0-9_.+@-]$ ]] || return 1
    n=$((n + 1))
  done
  [ "$n" -gt 0 ]
}
_custom_check_from_answer() {  # what the user typed (gobuster · ~/x/y · apt:pkg) → check spec
  local a; a="$(_custom_trim "$1")"
  case "$a" in
    apt:*|pipx:*|cmd:*|file:*) ;;
    "~"/*|/*) a="file:$a" ;;
    "$HOME"/*) a="file:$a" ;;
    *) a="cmd:$a" ;;
  esac
  printf '%s' "${a/"file:$HOME/"/"file:~/"}"
}
_custom_check_human() {
  local p out="" parts; read -ra parts <<<"$1"
  for p in "${parts[@]}"; do
    out+="${out:+ or }"
    case "$p" in apt:*) out+="apt package '${p#*:}'" ;; pipx:*) out+="pipx app '${p#*:}'" ;; cmd:*) out+="command '${p#*:}'" ;; file:*) out+="${p#*:} exists" ;; esac
  done
  printf '%s' "$out"
}
_custom_expand() { printf '%s' "${1//file:\~\//file:$HOME/}"; }

# custom_normalize <commands> — apt needs root and can't be asked questions behind the spinner
custom_normalize() {
  local c="$1"
  # as root too: the file may be copied to a normal user's VM (and our sudo() is a no-op for root)
  c="$(sed -E 's/(^|[;&|][[:space:]]*)(apt|apt-get)([[:space:]]+(install|update|upgrade))/\1sudo \2\3/g' <<<"$c")"
  grep -qE '(^|[[:space:]])(-[a-z]*y[a-z]*|--yes|--assume-yes)([[:space:]]|$)' <<<"$c" \
    || c="$(sed -E 's/\b(apt|apt-get)([[:space:]]+)install\b/\1\2install -y/g' <<<"$c")"
  printf '%s' "$c"
}

# custom_detect <commands> [name] — work out the "is it installed?" check from the install command.
# The last step that installs something wins (deps usually come first). Prints nothing if unsure.
custom_detect() {
  local want seg w words spec="" base="$TOOLS_DIR" i a args p dl=""
  want="$(_custom_key "${2:-}")"
  _abs() { local x="${1/#\~/$HOME}"; x="${x//\$HOME/$HOME}"; [[ "$x" == /* ]] || x="$base/$x"; realpath -ms -- "$x"; }
  while IFS= read -r seg; do
    read -ra words <<<"${seg//[\"\']/}"
    while [ "${#words[@]}" -gt 0 ]; do
      case "${words[0]}" in
        sudo) words=("${words[@]:1}"); while [[ "${words[0]:-}" == -* ]]; do words=("${words[@]:1}"); done ;;
        [A-Za-z_]*=*|env|command|time) words=("${words[@]:1}") ;;
        *) break ;;
      esac
    done
    [ "${#words[@]}" -gt 1 ] || continue
    args=()
    case "${words[0]} ${words[1]}" in
      "cd "*) base="$(_abs "${words[1]}")" ;;
      apt\ *|apt-get\ *)
        for ((i = 1; i < ${#words[@]}; i++)); do
          case "${words[$i]}" in -t|-o|-c) i=$((i + 1)) ;; -*) ;; *) args+=("${words[$i]}") ;; esac
        done
        [ "${args[0]:-}" = install ] || continue
        p=""
        for a in "${args[@]:1}"; do
          [[ "$a" == */* ]] && continue
          a="${a%%=*}"; [ -n "$p" ] || p="$a"
          [ "$(_custom_key "$a")" = "$want" ] && p="$a"
        done
        [ -n "$p" ] && spec="apt:$p" ;;
      "pipx install")
        for ((i = 2; i < ${#words[@]}; i++)); do
          case "${words[$i]}" in --python|--pip-args|--index-url|-i|--suffix|--preinstall) i=$((i + 1)) ;; -*) ;; *) args+=("${words[$i]}") ;; esac
        done
        a="${args[0]:-}"
        case "$a" in
          "") continue ;;
          *://*) a="${a%%#*}"; a="${a#*://}"; a="${a#*@*:}"; a="${a%%@*}"; a="${a%/}"; a="${a##*/}"; a="${a%.git}" ;;
          .|./*|/*|"~"*) a="$(_abs "$a")"; a="${a##*/}" ;;
          *) a="${a%%[\[=<>!~@]*}" ;;
        esac
        spec="pipx:$a" ;;
      "go install")
        a="${words[-1]}"; a="${a%%@*}"; a="${a%/}"
        [[ "$a" == *... || "$a" == -* || "$a" == . ]] && continue
        [[ "${a##*/}" =~ ^v[0-9]+$ ]] && a="${a%/*}"
        a="${a##*/}"; p="$GO_BIN/$a"; spec="cmd:$a file:${p/#"$HOME"\//\~/}" ;;
      "git clone")
        for ((i = 2; i < ${#words[@]}; i++)); do
          case "${words[$i]}" in --depth|-b|--branch|-c|--config|-j|--jobs|-o|--origin|--filter) i=$((i + 1)) ;; -*) ;; *) args+=("${words[$i]}") ;; esac
        done
        a="${args[0]:-}"; [ -n "$a" ] || continue
        a="${a%/}"; a="${a##*/}"; a="${a%.git}"
        p="$(_abs "${args[1]:-$a}")"; spec="file:${p/#"$HOME"\//\~/}/.git" ;;
      "cargo install"|"gem install"|"npm install"|"npm i")
        for a in "${words[@]:2}"; do [[ "$a" == -* ]] || args+=("$a"); done
        a="${args[0]:-}"; [[ "$a" == *://* || "$a" == */* || "$a" == .* ]] && a=""
        [ -n "$a" ] && spec="cmd:${a%%@*}" ;;
      curl\ *|wget\ *)
        for ((i = 1; i < ${#words[@]} - 1; i++)); do
          a="${words[$i]}"; p="${words[$((i + 1))]}"
          { [ "$a" = -o ] && [ "${words[0]}" = curl ]; } || { [ "$a" = -O ] && [ "${words[0]}" = wget ]; } || [ "$a" = --output ] || [ "$a" = --output-document ] || continue
          case "$p" in /tmp/*|-|*.zip|*.tar*|*.tgz|*.gz|*.xz|*.deb|*.sh|*://*) ;; *) p="$(_abs "$p")"; dl="file:${p/#"$HOME"\//\~/}" ;; esac
        done ;;
    esac
  done < <(sed -E 's/(&&|\|\||;|\|)/\n/g' <<<"$1")
  spec="${spec:-$dl}"
  [ -n "$spec" ] && _custom_check_ok "$spec" && printf '%s' "$spec"
  return 0
}

# custom_find_dup <key> <name> <check> [own-key] — print the tool that is already the same thing
custom_find_dup() {
  local k p q parts mine; mine="${4:-}"
  for k in "${!TOOL_NAME[@]}"; do
    [ "$k" = "$mine" ] && continue
    if [ "$k" = "$1" ] || [ "${TOOL_NAME[$k],,}" = "${2,,}" ]; then echo "$k"; return 0; fi
  done
  read -ra parts <<<"$(_custom_expand "$3")"
  for k in "${!TOOL_CHECK[@]}"; do
    [ "$k" = "$mine" ] && continue
    for p in "${parts[@]}"; do for q in ${TOOL_CHECK[$k]}; do [ "$p" = "$q" ] && { echo "$k"; return 0; }; done; done
  done
  return 1
}

# Overlay custom-tools.conf on the built-in tables (safe to call again after a change).
load_custom_tools() {
  local k c line key="" name="" cat="" desc="" chk="" cmd="" own mode v
  local rx_head='^\[([^]]*)\]$' rx_kv='^([a-z]+)[[:space:]]*=[[:space:]]*(.*)$'
  for k in "${CUSTOM_KEYS[@]}"; do
    c="${CUSTOM_CAT[$k]}"; v=" ${CATEGORY_TOOLS[$c]} "; v="${v/" $k "/ }"
    CATEGORY_TOOLS[$c]="$(_custom_trim "$v")"
    unset "TOOL_NAME[$k]" "TOOL_DESC[$k]" "TOOL_CHECK[$k]" "TOOL_STATE[$k]"
  done
  CUSTOM_CMD=(); CUSTOM_DESC=(); CUSTOM_CAT=(); CUSTOM_CHECK=(); CUSTOM_KEYS=(); CUSTOM_BAD=()
  [ -r "$CUSTOM_FILE" ] || return 0
  # it holds commands that run with your rights: only trust a file nobody else can write
  read -r own mode < <(stat -Lc '%u %a' "$CUSTOM_FILE" 2>/dev/null)
  if { [ "$own" != "$(id -u)" ] && [ "$own" != 0 ]; } || [ $(( 8#${mode:-777} & 2 )) -ne 0 ]; then
    CUSTOM_BAD+=("file ignored — it belongs to someone else or anyone can write to it. Fix: chmod 600 $CUSTOM_FILE (and chown it to you)")
    warn "$CUSTOM_FILE: ${CUSTOM_BAD[0]}" >&2; return 0
  fi
  _reg() {
    [ -n "$key" ] || return 0
    local why=""
    if ! [[ "$key" =~ ^[a-z][a-z0-9_]*$ ]]; then why="the [name] may only use a-z, 0-9 and _"
    elif [ -n "${CUSTOM_CMD[$key]:-}" ]; then why="listed twice — the first one is used"
    elif [ -n "${TOOL_NAME[$key]:-}" ]; then why="RedForge has this tool built in now — the built-in one is used"
    elif [ -z "$cat" ] || [ -z "${CATEGORY_LABEL[$cat]:-}" ]; then why="unknown category '${cat}'"
    elif [ -z "$cmd" ]; then why="no install command"
    elif ! _custom_check_ok "$chk"; then why="check '${chk}' isn't valid (apt:x pipx:x cmd:x file:~/x)"
    fi
    if [ -n "$why" ]; then CUSTOM_BAD+=("[$key] $why"); return 0; fi
    _custom_name_ok "$name" || name="$key"
    desc="${desc//\\/}"
    CUSTOM_KEYS+=("$key"); CUSTOM_CMD[$key]="$cmd"; CUSTOM_DESC[$key]="$desc"; CUSTOM_CAT[$key]="$cat"; CUSTOM_CHECK[$key]="$chk"
    TOOL_NAME[$key]="$name"; TOOL_DESC[$key]="[custom] ${desc:-added by you}"; TOOL_CHECK[$key]="$(_custom_expand "$chk")"
    CATEGORY_TOOLS[$cat]+=" $key"
  }
  while IFS= read -r line || [ -n "$line" ]; do
    line="$(_custom_trim "${line%$'\r'}")"
    case "$line" in ''|'#'*) continue ;; esac
    if [[ "$line" =~ $rx_head ]]; then
      v="${BASH_REMATCH[1]}"; _reg   # _reg runs its own matches, so keep ours first
      key="$v"; name="$key"; cat=""; desc=""; chk=""; cmd=""
    elif [[ "$line" =~ $rx_kv ]]; then
      v="${BASH_REMATCH[2]}"
      case "${BASH_REMATCH[1]}" in
        name) name="$v" ;; category) cat="$v" ;; description) desc="$v" ;; check) chk="$v" ;;
        install) cmd+="${cmd:+$'\n'}$v" ;;
      esac
    fi
  done < "$CUSTOM_FILE"
  _reg
  for v in "${CUSTOM_BAD[@]}"; do warn "custom-tools.conf: $v" >&2; done
  return 0
}

# Replace (or, with no other arguments, delete) one block; every other line of the file is kept.
custom_write() {  # key [name cat desc check cmd]
  local key="$1" tmp line
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would $([ $# -gt 1 ] && echo save || echo remove) [$key] in $CUSTOM_FILE"; return 0
  fi
  mkdir -p "$STATE_DIR" && tmp="$(mktemp "$STATE_DIR/.custom.XXXXXX")" || return 1
  {
    if [ -f "$CUSTOM_FILE" ]; then
      awk -v k="[$key]" '{ t=$0; gsub(/^[ \t]+|[ \t\r]+$/, "", t) } t ~ /^\[.*\]$/ { drop=(t==k) } !drop' "$CUSTOM_FILE"
    else
      printf '# %s — your own tools. Manage with: ./%s custom   (or edit by hand)\n# The install lines run exactly as written: only add commands you trust.\n# Copy this file to a new VM (same path) to have the same tools there.\n' "$APP_NAME" "$APP_CMD"
    fi
    if [ $# -gt 1 ]; then
      printf '\n[%s]\nname = %s\ncategory = %s\ndescription = %s\ncheck = %s\n' "$key" "$2" "$3" "$4" "$5"
      while IFS= read -r line; do [ -n "$line" ] && printf 'install = %s\n' "$line"; done <<<"$6"
    fi
  } | cat -s > "$tmp" || { rm -f "$tmp"; return 1; }
  [ -f "$CUSTOM_FILE" ] && cp -p "$CUSTOM_FILE" "$CUSTOM_FILE.bak"
  mv -f "$tmp" "$CUSTOM_FILE"     # mktemp made it 600
}

custom_install() {  # key — called by install_tool for custom tools
  local key="$1" name="${TOOL_NAME[$1]}" cmd="${CUSTOM_CMD[$1]}" line
  tool_is_installed "$key" && { skip "$name"; return 0; }
  if [ "$STRICT" = true ] && { [[ "${CUSTOM_CHECK[$key]}" != apt:* ]] || grep -qE '\b(curl|wget|git|pipx?|pip3|go|cargo|npm|gem)\b[[:space:]]' <<<"$cmd"; }; then
    error "$name: custom command, nothing to verify it against — refused by --strict."; return 1
  fi
  grep -qE '(^|[;&|[:space:]])pipx[[:space:]]' <<<"$cmd" && check_tool pipx pipx
  grep -qE '(^|[;&|[:space:]])go[[:space:]]+install' <<<"$cmd" && check_tool go golang-go
  grep -qE '(^|[;&|[:space:]])git[[:space:]]|git\+' <<<"$cmd" && check_tool git git
  grep -qE '(^|[;&|[:space:]])curl[[:space:]]' <<<"$cmd" && check_tool curl curl
  if [ "$DRY_RUN" = true ]; then
    while IFS= read -r line; do printf '%s[dry-run]%s Installing %s (custom): %s\n' "$DIM" "$NC" "$name" "$line"; done <<<"$cmd"
    return 0
  fi
  mkdir -p "$TOOLS_DIR"
  run_step "Installing $name (custom command)" env -C "$TOOLS_DIR" bash -eo pipefail -c "$cmd" || return 1
  pipx_cache_clear; hash -r
  if ! tool_is_installed "$key"; then
    error "$name: the command finished, but the check ($(_custom_check_human "${CUSTOM_CHECK[$key]}")) doesn't find it."
    note "If the tool works, the check is wrong — fix it with: ./${APP_CMD} custom edit $key"
    return 1
  fi
  grep -qE '\bgo[[:space:]]+install' <<<"$cmd" && go_path_to_zshrc
  return 0
}

custom_show() {  # name key cat desc check cmd
  local line first=1 st="not installed yet" p parts
  read -ra parts <<<"$(_custom_expand "$5")"
  for p in "${parts[@]}"; do
    case "$p" in
      apt:*) is_installed_apt "${p#*:}" && st="installed now" ;; pipx:*) is_installed_pipx "${p#*:}" && st="installed now" ;;
      cmd:*) is_installed_cmd "${p#*:}" && st="installed now" ;; file:*) is_installed_file "${p#*:}" && st="installed now" ;;
    esac
  done
  printf '\n  %sName%s         %s\n' "$BOLD" "$NC" "$1"
  printf '  %sCategory%s     %s\n' "$BOLD" "$NC" "${CATEGORY_LABEL[$3]}"
  [ -n "$4" ] && printf '  %sAbout%s        %s\n' "$BOLD" "$NC" "$4"
  while IFS= read -r line; do
    if [ "$first" = 1 ]; then printf '  %sInstalls with%s %s%s%s\n' "$BOLD" "$NC" "$GREEN" "$line" "$NC"; first=0
    else printf '                %s%s%s\n' "$GREEN" "$line" "$NC"; fi
  done <<<"$6"
  printf '  %sInstalled if%s %s %s(%s)%s\n' "$BOLD" "$NC" "$(_custom_check_human "$5")" "$DIM" "$st" "$NC"
  printf '  %sCommand%s      ./%s install %s %s\n\n' "$BOLD" "$NC" "$APP_CMD" "$3" "$2"
}
custom_warnings() {  # check cmd
  local pkg
  grep -qE '(curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh\b|(ba|z)?sh[[:space:]]+(-c[[:space:]]+[^[:space:]]?\$\(|<\()(curl|wget)' <<<"$2" \
    && warn "This runs a script straight from the internet with your rights. Save it only if you trust that site."
  grep -qE '\bpip3?[[:space:]]+install' <<<"$2" && ! grep -qE 'venv|break-system-packages' <<<"$2" \
    && warn "Kali and Parrot block 'pip install' outside a virtualenv — use 'pipx install …' instead."
  if [[ "$1" == apt:* ]]; then
    pkg="${1#apt:}"; pkg="${pkg%% *}"
    apt_available "$pkg" || warn "'$pkg' isn't in this machine's apt repos — check the spelling, or run: sudo apt update"
  fi
  return 0
}
custom_dup_msg() { # existing-key
  local c found=""
  for c in "${CATEGORY_KEYS[@]}"; do [[ " ${CATEGORY_TOOLS[$c]} " == *" $1 "* ]] && found="$c"; done
  warn "RedForge already has this tool: ${TOOL_NAME[$1]} (${CATEGORY_LABEL[$found]}). Nothing added."
  note "Install it with: ./${APP_CMD} install $found $1"
}

custom_pick_category() {  # [current] → CUSTOM_ANS
  local c i=0 start=0 a
  if ui_interactive; then
    ui_reset; UI_HDRFN=ui_header_main; UI_TITLE="Which category?"
    ui_head "CATEGORY"; i=1
    for c in "${CATEGORY_KEYS[@]}"; do
      [ "$c" = "${1:-}" ] && start=$i
      ui_item "${CATEGORY_LABEL[$c]}" "$c" "The tool is listed here and installed with this category." "$c" "$DIM"; i=$((i + 1))
    done
    UI_HINT="↑↓ move · enter choose · esc cancel"; UI_START="$start"
    [ "$start" = 0 ] && UI_START=""
    ui_run; clear 2>/dev/null || true
    [ "$UI_RET" = enter ] || return 1
    CUSTOM_ANS="${UI_VAL[$UI_PICK]}"; return 0
  fi
  for c in "${CATEGORY_KEYS[@]}"; do i=$((i + 1)); printf '  %2d) %s\n' "$i" "${CATEGORY_LABEL[$c]}"; done
  while true; do
    read -rp "$(echo -e "${CYAN}?${NC} Category (number or name)${1:+ [$1]}: ")" a || return 1
    a="${a:-${1:-}}"
    [[ "$a" =~ ^[0-9]+$ ]] && [ "$a" -ge 1 ] && [ "$a" -le "$i" ] && a="${CATEGORY_KEYS[$((a - 1))]}"
    [ -n "$a" ] && [ -n "${CATEGORY_LABEL[$a]:-}" ] && { CUSTOM_ANS="$a"; return 0; }
    warn "Pick a number from 1 to $i."
  done
}

# custom_form [key] — ask for everything, show it, save. With a key: edit that tool.
custom_form() {
  local ekey="${1:-}" name="" key cmd="" line desc="" cat="" chk="" dup a old_cmd="" n
  if [ -n "$ekey" ]; then
    name="${TOOL_NAME[$ekey]}"; old_cmd="${CUSTOM_CMD[$ekey]}"; desc="${CUSTOM_DESC[$ekey]}"; cat="${CUSTOM_CAT[$ekey]}"; chk="${CUSTOM_CHECK[$ekey]}"
    section "Edit ${name}"; note "Change what you need; Enter keeps the text shown."
  else
    section "Add your own tool"; note "Type the name and the command you'd use to install it. Enter on an empty name cancels."
  fi
  echo ""
  while true; do
    read -rep "$(echo -e "${CYAN}?${NC} Name: ")" -i "$name" name || return 1
    name="$(_custom_trim "$name")"
    [ -n "$name" ] || { note "Cancelled — nothing saved."; return 1; }
    _custom_name_ok "$name" || { warn "Use letters, digits, spaces and . _ + - / ( ), up to 40 characters."; continue; }
    key="${ekey:-$(_custom_key "$name")}"
    [ -n "$key" ] || { warn "The name needs at least one letter or digit."; continue; }
    if dup="$(custom_find_dup "$key" "$name" "" "$ekey")"; then
      custom_dup_msg "$dup"
      [ -n "${CUSTOM_CMD[$dup]:-}" ] && note "It's one of your custom tools — change it with: ./${APP_CMD} custom edit $dup"
      return 1
    fi
    break
  done
  while true; do
    cmd=""; n=0
    while true; do
      a=""; [ -n "$old_cmd" ] && a="$(sed -n "$((n + 1))p" <<<"$old_cmd")"
      read -rep "$(echo -e "${CYAN}?${NC} $([ "$n" = 0 ] && echo "Install command" || echo "Next command (Enter = done)"): ")" -i "$a" line || return 1
      line="$(_custom_trim "$line")"
      [ -n "$line" ] || break
      cmd+="${cmd:+$'\n'}$line"; n=$((n + 1))
    done
    [ -n "$cmd" ] || { note "Cancelled — nothing saved."; return 1; }
    if ! a="$(bash -n -c "$cmd" 2>&1)"; then warn "That isn't a valid command: ${a##*: }"; old_cmd="$cmd"; continue; fi
    break
  done
  cmd="$(custom_normalize "$cmd")"
  a="$(custom_detect "$cmd" "$name")"
  if [ -n "$ekey" ] && [ "$cmd" = "${CUSTOM_CMD[$ekey]}" ]; then a="$chk"; fi
  while true; do
    if [ -z "$a" ]; then
      note "I can't tell from the command how to check that it's installed."
      read -rep "$(echo -e "${CYAN}?${NC} Which command does it add (e.g. gobuster), or a file/folder it creates: ")" a || return 1
      [ -n "$a" ] || { note "Cancelled — nothing saved."; return 1; }
    elif [ -n "$ekey" ]; then
      read -rep "$(echo -e "${CYAN}?${NC} Installed when: ")" -i "$a" a || return 1
      [ -n "$a" ] || continue
    fi
    # an edited spec may hold several checks; a plain answer is one command or path
    [[ "$a" == *:* ]] || a="$(_custom_check_from_answer "$a")"
    if _custom_check_ok "$a"; then chk="$a"; break; fi
    warn "Use a command name, a path without spaces (~/…), or apt:package / pipx:app."; a=""
  done
  if dup="$(custom_find_dup "$key" "$name" "$chk" "$ekey")"; then custom_dup_msg "$dup"; return 1; fi
  custom_pick_category "$cat" || { note "Cancelled — nothing saved."; return 1; }
  cat="$CUSTOM_ANS"
  read -rep "$(echo -e "${CYAN}?${NC} Short description (optional): ")" -i "$desc" desc || return 1
  desc="$(printf '%s' "$desc" | tr -d '\000-\037\\')"
  custom_show "$name" "$key" "$cat" "$desc" "$chk" "$cmd"
  custom_warnings "$chk" "$cmd"
  read -rp "$(echo -e "${CYAN}?${NC} Save it? This command runs as shown, with your rights. [Y/n]: ")" a || return 1
  [[ "$a" =~ ^[Nn]$ ]] && { note "Nothing saved."; return 1; }
  custom_finish "$key" "$name" "$cat" "$desc" "$chk" "$cmd" || return 1
  [ "$DRY_RUN" = true ] && return 0
  if [ -z "$ekey" ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Add it to your personal toolset too (New VM setup installs that)? [y/N]: ")" a || return 0
    [[ "$a" =~ ^[Yy]$ ]] && cmd_my_toolset add "$key"
  fi
  if ! tool_is_installed "$key"; then
    read -rp "$(echo -e "${CYAN}?${NC} Install it now? [Y/n]: ")" a || return 0
    [[ "$a" =~ ^[Nn]$ ]] || install_tool "$key"
  fi
  return 0
}
custom_finish() {  # key name cat desc check cmd — write and reload
  custom_write "$@" || { error "Couldn't write $CUSTOM_FILE"; return 1; }
  [ "$DRY_RUN" = true ] && return 0
  load_custom_tools; SCAN_DIRTY=1
  [ -n "${CUSTOM_CMD[$1]:-}" ] || { error "Saved, but it didn't load back — check $CUSTOM_FILE"; return 1; }
  info "$2 saved to ${CUSTOM_FILE/#$HOME/\~} — it's now in ${CATEGORY_LABEL[$3]}."
}

custom_remove() {  # key — drop it from RedForge (offers to uninstall it first)
  local key="$1" name="${TOOL_NAME[$1]}" a
  if tool_is_installed "$key"; then
    if [ -t 0 ] && [ "$ASSUME_YES" != true ]; then
      read -rp "$(echo -e "${CYAN}?${NC} ${name} is installed. Uninstall it from this machine too? [y/N]: ")" a || return 1
      if [[ "$a" =~ ^[Yy]$ ]]; then uninstall_tool "$key"; tool_is_installed "$key" && { warn "Still installed — kept in your list."; return 1; }; fi
    else note "$name stays installed on this machine — only the RedForge entry goes."; fi
  fi
  custom_write "$key" || return 1
  [ "$DRY_RUN" = true ] && return 0
  if [[ " $MY_TOOLSET " == *" $key "* ]] && [ "$TOOLSET_CUSTOM" = true ]; then
    local t keep=(); for t in $MY_TOOLSET; do [ "$t" = "$key" ] || keep+=("$t"); done; save_my_toolset "${keep[@]}"
  fi
  state_load
  [ -n "${ST_METHOD[$key]:-}" ] && { unset "ST_METHOD[$key]" "ST_REF[$key]" "ST_DATE[$key]" "ST_SRC[$key]"; state_save; }
  load_custom_tools; SCAN_DIRTY=1
  info "$name removed from RedForge (previous file: ${CUSTOM_FILE/#$HOME/\~}.bak)."
}

custom_list() {
  pipx_cache_load
  local k
  if [ "${#CUSTOM_KEYS[@]}" -eq 0 ]; then note "No custom tools yet. Add one with: ./${APP_CMD} add-tool"; return 0; fi
  for k in "${CUSTOM_KEYS[@]}"; do
    printf '  %s%s%s %s %s[%s %s]%s\n' "$GREEN" "${TOOL_NAME[$k]}" "$NC" "$(tool_status_badge "$k")" "$DIM" "${CUSTOM_CAT[$k]}" "$k" "$NC"
    printf '%s\n' "${CUSTOM_CMD[$k]}" | sed 's/^/      /'
  done
  echo -e "\n  ${DIM}${#CUSTOM_KEYS[@]} custom tool(s) in $CUSTOM_FILE${NC}"
}

_custom_usage() {
  error "Usage: ./${APP_CMD} add-tool                 (asks for everything)"
  echo  "       ./${APP_CMD} add-tool --name \"Gobuster\" --cmd \"sudo apt install -y gobuster\" --category recon"
  echo  "                          [--desc \"…\"] [--check gobuster|~/path|apt:pkg|pipx:app] [--install] [--yes]"
  echo  "       ./${APP_CMD} custom [list | edit <tool> | remove <tool> | path]"
}
cmd_add_tool() {
  local name="" cmd="" cat="" desc="" chk="" now=false key dup a
  if [ $# -eq 0 ]; then
    [ -t 0 ] || { _custom_usage; return 1; }
    custom_form; return
  fi
  while [ $# -gt 0 ]; do
    case "$1" in
      --name|--cmd|--category|--desc|--check)
        [ $# -ge 2 ] || { _custom_usage; return 1; }
        case "$1" in --name) name="$2" ;; --cmd) cmd+="${cmd:+$'\n'}$2" ;; --category) cat="$2" ;; --desc) desc="$2" ;; --check) chk="$2" ;; esac
        shift 2 ;;
      --install) now=true; shift ;;
      *) error "Unknown option: $1 (put the install command in quotes after --cmd)"; _custom_usage; return 1 ;;
    esac
  done
  { [ -n "$name" ] && [ -n "$cmd" ] && [ -n "$cat" ]; } || { error "--name, --cmd and --category are needed."; _custom_usage; return 1; }
  name="$(_custom_trim "$name")"; _custom_name_ok "$name" || { error "Name: letters, digits, spaces and . _ + - / ( ), up to 40 characters."; return 1; }
  key="$(_custom_key "$name")"
  [ -n "${CATEGORY_LABEL[$cat]:-}" ] || { error "Unknown category '$cat'. Categories: ${CATEGORY_KEYS[*]}"; return 1; }
  a="$(bash -n -c "$cmd" 2>&1)" || { error "The install command isn't valid shell: ${a##*: }"; return 1; }
  cmd="$(custom_normalize "$cmd")"; desc="$(printf '%s' "$desc" | tr -d '\000-\037\\')"
  if [ -n "$chk" ]; then [[ "$chk" == *:* ]] || chk="$(_custom_check_from_answer "$chk")"; else chk="$(custom_detect "$cmd" "$name")"; fi
  [ -n "$chk" ] || { error "Can't tell from the command how to check it's installed — add --check <command it adds, or a path>."; return 1; }
  _custom_check_ok "$chk" || { error "Check '$chk' isn't valid: a command name, a path without spaces, apt:pkg or pipx:app."; return 1; }
  if dup="$(custom_find_dup "$key" "$name" "$chk")"; then custom_dup_msg "$dup"; return 1; fi
  custom_show "$name" "$key" "$cat" "$desc" "$chk" "$cmd"
  custom_warnings "$chk" "$cmd"
  if [ "$ASSUME_YES" != true ] && [ "$DRY_RUN" != true ]; then
    [ -t 0 ] || { warn "Not a terminal — re-run with --yes to save it."; return 1; }
    read -rp "$(echo -e "${CYAN}?${NC} Save it? This command runs as shown, with your rights. [Y/n]: ")" a || return 1
    [[ "$a" =~ ^[Nn]$ ]] && { note "Nothing saved."; return 1; }
  fi
  custom_finish "$key" "$name" "$cat" "$desc" "$chk" "$cmd" || return 1
  if [ "$now" = true ] && [ "$DRY_RUN" != true ]; then install_tool "$key"; fi
}
cmd_custom() {
  local sub="${1:-}" k
  case "$sub" in
    "") if ui_interactive; then custom_menu_ui; else custom_list; fi ;;
    list) custom_list ;;
    path) echo "$CUSTOM_FILE" ;;
    add) shift; cmd_add_tool "$@" ;;
    edit|remove|rm)
      [ -n "${2:-}" ] || { _custom_usage; return 1; }
      k="$(resolve_tool_key "$2")" && [ -n "${CUSTOM_CMD[$k]:-}" ] || { error "'$2' isn't one of your custom tools. See: ./${APP_CMD} custom list"; return 1; }
      if [ "$sub" = edit ]; then
        [ -t 0 ] || { error "Editing needs a terminal — or edit $CUSTOM_FILE by hand."; return 1; }
        custom_form "$k"
      else custom_remove "$k"; fi ;;
    *) _custom_usage; return 1 ;;
  esac
}
custom_menu_ui() {
  local start="" k v
  while true; do
    ui_reset
    UI_HDRFN=ui_header_main; UI_TITLE="My custom tools"
    ui_head "ADD"
    ui_item "Add a tool…" add "Type a name and the install command (apt, pipx, go install, git clone, or any command). It joins the category you choose, install-all, updates and uninstall." "" ""
    if [ "${#CUSTOM_KEYS[@]}" -gt 0 ]; then
      ui_head "YOUR TOOLS"
      for k in "${CUSTOM_KEYS[@]}"; do
        if tool_is_installed "$k"; then v="installed"; else v="not installed"; fi
        ui_item "${TOOL_NAME[$k]}" "t:$k" "${CUSTOM_CMD[$k]//$'\n'/ ; }" "$v" "$([ "$v" = installed ] && echo "$GREEN" || echo "$DIM")"
      done
    fi
    ui_item "Back" back "Saved in ${CUSTOM_FILE/#$HOME/\~}" "" ""
    UI_HINT="↑↓ move · enter open · esc back"; UI_START="$start"
    ui_run
    [ "$UI_RET" = enter ] || return 0
    start="$UI_PICK"; clear 2>/dev/null || true
    case "${UI_VAL[$UI_PICK]}" in
      add) custom_form; pauseenter ;;
      t:*) custom_tool_ui "${UI_VAL[$UI_PICK]#t:}"; start="" ;;
      back) return 0 ;;
    esac
  done
}
custom_tool_ui() {  # key
  local k="$1"
  ui_reset
  UI_HDRFN=ui_header_main; UI_TITLE="${TOOL_NAME[$k]} — ${CATEGORY_LABEL[${CUSTOM_CAT[$k]}]}"
  ui_head "ACTIONS"
  if tool_is_installed "$k"; then ui_item "Uninstall" uninstall "Remove it from this machine (shows the plan and asks). It stays in your list." "" ""
  else ui_item "Install" install "${CUSTOM_CMD[$k]//$'\n'/ ; }" "" ""; fi
  ui_item "Edit" edit "Change the name, command, check, category or description." "" ""
  ui_item "Remove from RedForge" remove "Delete it from your list. Asks whether to uninstall it too." "" ""
  ui_item "Back" back "" "" ""
  UI_HINT="↑↓ move · enter run · esc back"; UI_START=""
  ui_run
  [ "$UI_RET" = enter ] || return 0
  clear 2>/dev/null || true
  case "${UI_VAL[$UI_PICK]}" in
    install) install_tool "$k" ;; uninstall) uninstall_tool "$k" ;;
    edit) custom_form "$k" ;; remove) custom_remove "$k" ;; back) return 0 ;;
  esac
  SCAN_DIRTY=1; pauseenter
}

