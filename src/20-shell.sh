# ═════════════════════════════════════════════════════════════════
# SHELL SETUP — zsh, plugins, prompt styles
#
# Writes managed blocks into ~/.zshrc, each wrapped in
# "# redforge-<name>-start" / "# redforge-<name>-end" markers so re-running
# refreshes the same block instead of appending a second, conflicting copy
# (duplicate history settings, two competing PROMPT= assignments where only
# the last one wins).
# ═════════════════════════════════════════════════════════════════

preflight_shell() {
  step "Checking shell dependencies..."
  check_tool zsh zsh
  check_tool fzf fzf
  check_pkg zsh-autosuggestions
  check_pkg zsh-syntax-highlighting
}

# ═════════════════════════════════════════════════════════════════
# PROMPT STYLES, COLOR THEMES AND SHELL EXTRAS
#
# Every style is plain zsh (no framework, no plugin manager) except
# Starship, which is one binary. A choice is saved in
# ~/.config/redforge/shell.conf and written to ~/.zshrc as the managed
# block "# redforge-prompt-start … end" (extras: "redforge-extras").
# Previews are rendered by zsh itself (print -P), so what the picker
# shows is exactly what your terminal will draw.
# ═════════════════════════════════════════════════════════════════
SHELL_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/redforge/shell.conf"
PROMPT_STYLES=(classic exegol hud minimal powerline report starship)
declare -A PROMPT_STYLE_LABEL=(
  [classic]="Classic — two-line skull frame (default)"
  [exegol]="Exegol — timestamp on every prompt"
  [hud]="Pentest HUD — client, target, VPN IP, time, exit code"
  [minimal]="Minimal — one line, details on the right"
  [powerline]="Powerline — colored blocks (needs a Powerline/Nerd font)"
  [report]="Report — clean for screenshots: time and target, nothing about you"
  [starship]="Starship — modern prompt engine with presets"
)
# What a prompt can show besides user, host and path. Every style draws the same parts its own way;
# PROMPT_SHOW="" = the style's own default, "none" = nothing.
PROMPT_PARTS=(client target vpn git venv took exit clock)
declare -A PROMPT_PART_LABEL=(
  [client]="Client — the active engagement"
  [target]="Target — what settarget holds"
  [vpn]="VPN IP — with a red warning when it drops"
  [git]="Git branch"
  [venv]="Python venv"
  [took]="Duration — for commands of 2 seconds or more"
  [exit]="Exit code — when a command failed"
  [clock]="Time you pressed Enter"
)
declare -A PROMPT_PART_DESC=(
  [client]="The name you gave 'engage', with a dot while this terminal is recorded. Needs the Engagements extra."
  [target]="Shown while a target is set, in every open terminal."
  [vpn]="Shown while a VPN is up — the address your reverse shells should call back to. If it goes away you get a red '✘ vpn down' in every terminal until it's back. 'vpnok' clears it when you disconnected yourself."
  [git]="Shown inside a git repository. Read straight from the .git folder: no git command runs, so it's fast and safe in repositories you don't trust."
  [venv]="The active virtual environment."
  [took]="On the prompt after a slow command: took 42s."
  [exit]="On the prompt after a failed command: ✘ 1."
  [clock]="Stamped on the prompt line when you run a command, for matching your actions to the client's logs."
)
declare -A PROMPT_SHOW_DEFAULT=(
  [classic]="venv took clock" [exegol]="venv took clock" [hud]="client target vpn venv took exit clock"
  [minimal]="venv took exit clock" [powerline]="venv took exit clock" [report]="target clock" [starship]="git venv took exit clock"
)
prompt_shown() { case "$PROMPT_SHOW" in "") echo "${PROMPT_SHOW_DEFAULT[${1:-$PROMPT_STYLE}]}" ;; none) ;; *) echo "$PROMPT_SHOW" ;; esac; }
prompt_shows() { [[ " $(prompt_shown "${2:-}") " == *" $1 "* ]]; }   # <part> [style]
# settarget is needed by: the helpers and engage extras, and a prompt that shows the target
shell_target_wanted() { [[ " $SHELL_EXTRAS_ON " == *" helpers "* || " $SHELL_EXTRAS_ON " == *" engage "* ]] || prompt_shows target "${1:-}"; }
declare -A PROMPT_STYLE_DESC=(
  [classic]="What you have today: ┌──(user💀host)-[path] / └─\$ with the Python venv shown live in the frame. Plain zsh."
  [exegol]="Exegol's layout: [date time (zone)] host path #. Every command in your scrollback and logs carries the time you pressed Enter — handy for matching actions to client logs in a report."
  [hud]="Built for engagements: clock, your tun0 VPN IP (HTB/OSCP/client VPN), the current target (settarget 10.10.10.5), venv, and the last exit code when it failed."
  [minimal]="Short and quiet: path and ❯ on the left; failed exit code and clock on the right. Leaves the whole line for long commands."
  [powerline]="Solid colored segments with arrow separators: user💀host, path, venv, and a red ✘ segment when a command fails. The arrows need the Powerline glyphs — RedForge installs fonts-powerline for them."
  [report]="For screenshots in client reports: [time] target $ and your command. No username, hostname, folder or skull, and a neutral window title. Easiest is a second terminal you keep for screenshots; tmux's bar leaves out the hostname too."
  [starship]="A fast Rust prompt (apt package). Use any RedForge color theme, or one of Starship's presets (Tokyo Night, Gruvbox Rainbow…). Shows git, venv, command duration and status. If it isn't installed, RedForge offers to install it so you can see it."
)
PROMPT_THEMES=(kali-red matrix red-team blue-team purple-team cyberpunk blood ghost dracula tokyo-night)
# theme → 10 colors (zsh names or 256-color numbers):
#   frame user host path accent skull error | powerline: segment-1 bg, segment-1 text, segment-2 bg
# Picked for contrast on a dark terminal: bright, saturated foregrounds; dark segment backgrounds.
declare -A PROMPT_THEME_COLORS=(
  [kali-red]="red green green white yellow red red 160 231 236"
  [matrix]="28 46 157 194 226 46 196 46 16 22"
  [red-team]="196 231 196 231 214 196 196 124 231 234"
  [blue-team]="33 231 45 231 226 45 196 25 231 17"
  [purple-team]="99 196 45 231 226 201 196 54 231 234"
  [cyberpunk]="201 51 226 231 46 201 196 51 16 53"
  [blood]="160 231 196 231 208 160 196 88 231 234"
  [ghost]="245 231 231 231 250 250 196 252 16 236"
  [dracula]="141 84 212 231 228 203 203 141 16 236"
  [tokyo-night]="111 149 176 231 222 204 204 111 16 236"
)
declare -A PROMPT_THEME_DESC=(
  [kali-red]="Red frame, green user and host — the current Kali look (default)."
  [matrix]="Green on black: dim frame, bright user, pale path, yellow venv, red errors; what you type is white. Comes with a pure-black terminal scheme."
  [red-team]="Bright red frame, white user and path, red host. High contrast."
  [blue-team]="Electric blue frame, white user, cyan host, white path."
  [purple-team]="Red user, blue host on a violet frame — red and blue together."
  [cyberpunk]="Neon: magenta frame, cyan user, yellow host."
  [blood]="Dark crimson frame, white user, orange accents."
  [ghost]="White and grey only; red appears only for errors. Calm for long sessions."
  [dracula]="Purple frame, green user, pink host — Dracula palette."
  [tokyo-night]="Blue frame, green user, magenta host — Tokyo Night."
)
# ── your own theme ("custom") ──
# Ten colors like the table above, plus the theme they started from (its typing colors and terminal
# tint are used where you changed nothing). Saved as CUSTOM="<base> <10 numbers>" in shell.conf.
CUSTOM_BASE=""
COLOR_SLOTS=(frame user host path accent skull error block blocktext block2)
declare -A COLOR_SLOT_LABEL=(
  [frame]="Frame" [user]="Username" [host]="Hostname" [path]="Folder" [accent]="Accent" [skull]="Skull" [error]="Errors"
  [block]="First block" [blocktext]="First block text" [block2]="Other blocks"
)
declare -A COLOR_SLOT_DESC=(
  [frame]="The lines and brackets, and the $ you type after." [user]="Also the VPN IP, and the commands you type (never in red: that means a typo)." [host]="Your machine's name."
  [path]="The current folder." [accent]="Venv, client, git branch, duration and clock, and quoted text you type." [skull]="Colors the emoji only in fonts that draw it as a plain symbol."
  [error]="Failed commands, the target, and root." [block]="Background of user and host. Powerline, Starship and tmux only."
  [blocktext]="Text on that first block. Powerline, Starship and tmux only." [block2]="Background of the other blocks: best kept dark. Powerline, Starship and tmux only."
)
COLOR_PALETTE=(196:red 160:"dark red" 203:coral 208:orange 214:amber 226:yellow 229:cream 190:lime 118:"light green" 46:green 34:"dark green" 48:mint 51:cyan 45:"sky blue"
  39:azure 33:blue 27:"deep blue" 111:"soft blue" 99:violet 141:lavender 201:magenta 213:pink 205:rose 231:white 250:"light grey" 244:grey 238:"dark grey"
  236:charcoal 234:"near black" 16:black 88:maroon 52:"deep maroon" 22:forest 17:navy 54:indigo 53:plum)
color_num() {  # number, name or #rrggbb → 0-255 on stdout; 1 if it's none of those
  local e v="${1,,}" n
  if [[ "$v" =~ ^[0-9]{1,3}$ ]]; then n=$((10#$v)); [ "$n" -le 255 ] && echo "$n"; return; fi
  if [[ "$v" =~ ^#?([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$ ]]; then
    # nearest of the 6×6×6 cube and the grey ramp
    awk -v r=$((16#${BASH_REMATCH[1]})) -v g=$((16#${BASH_REMATCH[2]})) -v b=$((16#${BASH_REMATCH[3]})) 'function l(i) { return i ? 55 + 40 * i : 0 }
      BEGIN { m = 1e9
        for (i = 0; i < 216; i++) { d = (r-l(int(i/36)))^2 + (g-l(int(i/6)%6))^2 + (b-l(i%6))^2; if (d < m) { m = d; n = 16 + i } }
        for (i = 0; i < 24; i++) { v = 8 + 10 * i; d = (r-v)^2 + (g-v)^2 + (b-v)^2; if (d < m) { m = d; n = 232 + i } }
        print n }'
    return
  fi
  v="${v//gray/grey}"
  for e in "${COLOR_PALETTE[@]}"; do [ "${e#*:}" = "$v" ] && { echo "${e%%:*}"; return 0; }; done
  return 1
}
color_name() { local e; for e in "${COLOR_PALETTE[@]}"; do [ "${e%%:*}" = "$1" ] && { echo "${e#*:}"; return; }; done; echo "color $1"; }
color_is_red() { case "$1" in 1|9|52|88|124|160|196|197|red) return 0 ;; esac; return 1; }
theme_numbers() {  # theme → its ten colors as numbers
  local x out=""
  for x in ${PROMPT_THEME_COLORS[$1]}; do case "$x" in red) x=1 ;; green) x=2 ;; yellow) x=3 ;; blue) x=4 ;; white) x=7 ;; esac; out+="$x "; done
  echo "${out% }"
}
custom_theme_set() {  # <base> <10 numbers> — defines the theme; 1 and nothing changed if they aren't right
  local base="$1" x; shift
  [ $# -eq 10 ] && [ "$base" != custom ] && [ -n "${PROMPT_THEME_COLORS[$base]:-}" ] || return 1
  for x in "$@"; do [[ "$x" =~ ^[0-9]{1,3}$ ]] && [ "$((10#$x))" -le 255 ] || return 1; done
  CUSTOM_BASE="$base"; PROMPT_THEME_COLORS[custom]="$*"
  PROMPT_THEME_DESC[custom]="Your own colors, started from ${base}."
  TERM_BG[custom]="${TERM_BG[$base]}"; TERM_FG[custom]="${TERM_FG[$base]}"
  [[ " ${PROMPT_THEMES[*]} " == *" custom "* ]] || PROMPT_THEMES+=(custom)
}
custom_theme_slot() {  # <slot index> <number>
  local c; read -ra c <<<"${PROMPT_THEME_COLORS[custom]}"; c[$1]="$2"
  custom_theme_set "$CUSTOM_BASE" "${c[@]}"
}
# "redforge" = a Starship config generated from the RedForge theme you pick; the rest are Starship's own presets
STARSHIP_PRESETS=(redforge tokyo-night gruvbox-rainbow pastel-powerline catppuccin-powerline bracketed-segments plain-text-symbols no-nerd-font)
SHELL_EXTRAS=(helpers zoxide eza atuin engage safehist compact toolcolors)
declare -A SHELL_EXTRA_LABEL=(
  [helpers]="Pentest helpers — myip, tunip, settarget, serve, listen"
  [zoxide]="zoxide — 'z proj' jumps to folders you use often"
  [eza]="eza + bat — ls with colors/icons/git status, bat for syntax-highlighted files"
  [atuin]="atuin — searchable history with time, folder and exit code (local only)"
  [engage]="Engagements — 'engage acme' sets folder, target and domain everywhere"
  [safehist]="Safe history — commands with passwords or hashes aren't saved"
  [compact]="Compact history — old prompts shrink to one short line (zsh)"
  [toolcolors]="Matching colors — ls, fzf and bat follow your theme"
)
declare -A SHELL_EXTRA_DESC=(
  [helpers]="myip: every IPv4 per interface · tunip: your VPN IP · settarget/unsettarget: \$TARGET in every open terminal (shown in the HUD prompt) · serve [port]: web server here · listen [port]: rlwrap nc listener."
  [zoxide]="Learns the folders you cd into; 'z eng' jumps to ~/engagements/acme. Plain cd is untouched."
  [eza]="ls/ll/la/lt become eza (folders first, git status, tree view); bat (batcat on Debian) for reading files with highlighting. cat is not replaced."
  [atuin]="Replaces Ctrl+R with a full-screen search over a SQLite history that records when, where and with what exit code each command ran. Sync is off unless you register. Up-arrow keeps its normal behaviour."
  [engage]="One command per client: goes to ~/engagements/acme and sets \$TARGET and \$DOMAIN in every open terminal. 'engage log on' also records terminals, so 'engage transcript' can give you every command and its output with times. Recording is off until you turn it on."
  [safehist]="Things like -p 'Winter2024!', -H <hash>, user:pass@host or TOKEN=… stay out of the history file. In zsh the Up key still brings them back until you close the terminal. -p \"\$PASS\" and nmap -p 80 are saved as usual."
  [compact]="When you press Enter, the prompt above your command becomes just the time and ❯, so far more output fits on the screen. How a command ended (✘ 1, took 42s) stays under its output, if your prompt shows those. Works with every style."
  [toolcolors]="Folders, links and programs in ls and eza, the Tab menu, fzf's Ctrl+R window and bat's highlighting all use your theme. Private keys, .kdbx, .ccache and similar files stand out. Changes along with the theme."
)
declare -A SHELL_EXTRA_PKGS=([helpers]="rlwrap netcat-openbsd" [zoxide]="zoxide" [eza]="eza bat" [atuin]="atuin" [engage]="python3" [safehist]="" [compact]="" [toolcolors]="")
PROMPT_STYLE="classic"; PROMPT_THEME="kali-red"; STARSHIP_PRESET="redforge"; PROMPT_SHOW=""; SHELL_EXTRAS_ON="helpers"; SHELL_ROOT=""; SHELL_ALSO=""; SHELL_ALSO_SET=false

shell_conf_load() {
  PROMPT_STYLE="classic"; PROMPT_THEME="kali-red"; STARSHIP_PRESET="redforge"; PROMPT_SHOW=""; SHELL_EXTRAS_ON="helpers"; SHELL_ROOT=""; SHELL_ALSO=""; SHELL_ALSO_SET=false
  [ -r "$SHELL_CONF" ] || return 0
  local k v e
  v="$(sed -n 's/^CUSTOM="\([a-z0-9 -]*\)"$/\1/p' "$SHELL_CONF" | head -1)"
  # shellcheck disable=SC2086   # base + ten numbers, checked by the function
  [ -z "$v" ] || custom_theme_set $v || true
  while IFS='=' read -r k v; do
    v="${v%\"}"; v="${v#\"}"
    case "$k" in
      STYLE)    [[ " ${PROMPT_STYLES[*]} " == *" $v "* ]] && PROMPT_STYLE="$v" ;;
      THEME)    [ -n "${PROMPT_THEME_COLORS[$v]:-}" ] && PROMPT_THEME="$v" ;;
      SHOW)     if [ "$v" = none ]; then PROMPT_SHOW=none
                else PROMPT_SHOW="$(for e in "${PROMPT_PARTS[@]}"; do [[ " $v " == *" $e "* ]] && printf '%s ' "$e"; done)"; PROMPT_SHOW="${PROMPT_SHOW% }"; fi ;;
      STARSHIP) [[ " ${STARSHIP_PRESETS[*]} " == *" $v "* ]] && STARSHIP_PRESET="$v" ;;
      ALSO)     SHELL_ALSO_SET=true; SHELL_ALSO="$(for e in $v; do [ -n "${SHELL_ALSO_LABEL[$e]:-}" ] && printf '%s ' "$e"; done)"; SHELL_ALSO="${SHELL_ALSO% }" ;;
      ROOT)     case "$v" in yes|no) SHELL_ROOT="$v" ;; esac ;;
      EXTRAS)   SHELL_EXTRAS_ON="$(for e in $v; do [ -n "${SHELL_EXTRA_LABEL[$e]:-}" ] && printf '%s ' "$e"; done)"; SHELL_EXTRAS_ON="${SHELL_EXTRAS_ON% }" ;;
    esac
  done < "$SHELL_CONF"
}
shell_conf_save() {
  [ "$DRY_RUN" = true ] && return 0
  mkdir -p "${SHELL_CONF%/*}"
  printf 'STYLE="%s"\nTHEME="%s"\nSTARSHIP="%s"\nEXTRAS="%s"\nROOT="%s"\n' "$PROMPT_STYLE" "$PROMPT_THEME" "$STARSHIP_PRESET" "$SHELL_EXTRAS_ON" "$SHELL_ROOT" > "$SHELL_CONF"
  [ -z "$CUSTOM_BASE" ] || printf 'CUSTOM="%s %s"\n' "$CUSTOM_BASE" "${PROMPT_THEME_COLORS[custom]}" >> "$SHELL_CONF"
  [ -z "$PROMPT_SHOW" ] || printf 'SHOW="%s"\n' "$PROMPT_SHOW" >> "$SHELL_CONF"
  [ "$SHELL_ALSO_SET" != true ] || printf 'ALSO="%s"\n' "$SHELL_ALSO" >> "$SHELL_CONF"
}

# Colors for what you TYPE (zsh-syntax-highlighting + the autosuggestion "shadow"), per theme.
# A known command/alias/builtin, sudo-style precommands, the command after | && ;, flags, paths
# that exist, quoted strings and unknown commands each get their own color.
# prompt_hl_styles <theme>  → lines "style-key=value"; key "ghost" is the autosuggestion color.
prompt_hl_styles() {
  local c; read -r -a c <<<"${PROMPT_THEME_COLORS[${1:-kali-red}]:-${PROMPT_THEME_COLORS[kali-red]}}"
  # Kali's own typing style for every theme: the command and its flags in one color, existing
  # paths bold, quoted text yellow, | && ; > in a second color. red-team, blood and kali-red use
  # Kali's exact colors; the other themes use their own palette. Red only ever means "error".
  local cmd="fg=${c[1]}" path="bold" str="fg=${c[4]}" sep="fg=${c[0]},bold" ghost="fg=244" t="$1"
  [ "$t" = custom ] && t="$CUSTOM_BASE"
  case "$t" in
    kali-red|red-team|blood) cmd="fg=green"; str="fg=yellow"; sep="fg=blue,bold" ;;
    matrix)      cmd="fg=46";  path="fg=194,bold"; str="fg=229"; sep="fg=226,bold"; ghost="fg=65" ;;
    blue-team)   cmd="fg=45";  sep="fg=33,bold" ;;
    purple-team) cmd="fg=45";  sep="fg=201,bold" ;;
    cyberpunk)   str="fg=226" ;;
    ghost)       cmd="fg=231"; str="fg=252"; sep="fg=245,bold"; ghost="fg=246" ;;
  esac
  if [ "$1" = custom ]; then   # the base's typing colors, except where you changed the matching color
    local o; read -r -a o <<<"$(theme_numbers "$CUSTOM_BASE")"
    [ "${c[1]}" = "${o[1]}" ] || color_is_red "${c[1]}" || cmd="fg=${c[1]}"
    [ "${c[4]}" = "${o[4]}" ] || color_is_red "${c[4]}" || str="fg=${c[4]}"
    [ "${c[0]}" = "${o[0]}" ] || color_is_red "${c[0]}" || sep="fg=${c[0]},bold"
    [ "$cmd" != "fg=${c[1]}" ] || ! color_is_red "${c[1]}" || cmd="fg=green"     # red is for typos only
    [ "$sep" != "fg=${c[0]},bold" ] || ! color_is_red "${c[0]}" || sep="fg=blue,bold"
  fi
  local opt="$cmd"
  local k
  for k in command alias builtin function hashed-command arg0 suffix-alias global-alias autodirectory; do echo "$k=$cmd"; done
  echo "precommand=${cmd},underline"
  echo "reserved-word=${sep}"
  echo "commandseparator=${sep}"
  echo "redirection=${sep}"
  echo "unknown-token=fg=196,bold"
  echo "single-hyphen-option=$opt"
  echo "double-hyphen-option=$opt"
  echo "path=$path"
  echo "path_prefix=underline"
  echo "path_pathseparator="
  echo "path_prefix_pathseparator="
  for k in single-quoted-argument double-quoted-argument dollar-quoted-argument; do echo "$k=$str"; done
  echo "globbing=${sep}"
  echo "history-expansion=${sep}"
  echo "comment=fg=242"
  echo "default=none"
  echo "bracket-error=fg=196,bold"
  echo "ghost=$ghost"
}

# zsh code that applies those styles (works whether the plugin is sourced before or after)
prompt_hl_code() {
  local line k v
  echo "# what you type: highlighting + autosuggestion color for theme '$1'"
  echo "typeset -gA ZSH_HIGHLIGHT_STYLES"
  echo "ZSH_HIGHLIGHT_HIGHLIGHTERS=(main brackets)"
  while IFS= read -r line; do
    k="${line%%=*}"; v="${line#*=}"
    if [ "$k" = ghost ]; then echo "ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='$v'"
    else echo "ZSH_HIGHLIGHT_STYLES[$k]='$v'"; fi
  done < <(prompt_hl_styles "$1")
}

# The same styles as prompt escapes, for the preview: rf_hl_esc <style>  e.g. "fg=231,bold" → %F{231}%B
rf_hl_esc() {
  local out="" part IFS=,
  for part in $1; do
    case "$part" in fg=*) out+="%F{${part#fg=}}" ;; bg=*) out+="%K{${part#bg=}}" ;; bold) out+="%B" ;; underline) out+="%U" ;; esac
  done
  printf '%s' "$out"
}
# A typed command line in the theme's highlight colors (prompt escapes): idle = a command with its
# autosuggestion shadow; busy = sudo + a typo + flags + an existing path + a pipe into a second command.
prompt_hl_sample() {
  declare -A H=(); local line
  while IFS= read -r line; do H[${line%%=*}]="${line#*=}"; done < <(prompt_hl_styles "$1")
  local R='%f%k%b%u' hc ho hp hq hg hs hpre hbad
  hc="$(rf_hl_esc "${H[command]}")";   ho="$(rf_hl_esc "${H[single-hyphen-option]}")"
  hp="$(rf_hl_esc "${H[path]}")";      hq="$(rf_hl_esc "${H[single-quoted-argument]}")"
  hg="$(rf_hl_esc "${H[ghost]}")";     hs="$(rf_hl_esc "${H[commandseparator]}")"
  hpre="$(rf_hl_esc "${H[precommand]}")"; hbad="$(rf_hl_esc "${H[unknown-token]}")"
  if [ "${2:-idle}" != idle ]; then
    printf '%s' "${hpre}sudo${R} ${hbad}nmapp${R} ${ho}-sV${R} ${ho}-iL${R} ${hp}/etc/hosts${R} ${hs}|${R} ${hc}grep${R} ${ho}-i${R} ${hq}'dc01'${R}"
  else
    printf '%s' "${hc}nxc${R} smb 10.129.2.5 ${ho}-u${R} ${hq}'svc_sql'${R}${hg} -p 'Summer2026!' --shares${R}"
  fi
}

# Clocks and durations. A prompt is drawn when the previous command ends, so its clock alone says
# nothing about when you ran the next one: redraw it the moment Enter is pressed.
shell_timing_code() { cat <<'EOF'
# the time you pressed Enter (stamped on the prompt line), and how long commands of 2 s or more took
zmodload zsh/zle zsh/datetime 2>/dev/null   # the hook below needs the line editor loaded
autoload -Uz add-zsh-hook add-zle-hook-widget
typeset -g RF_STAMP='' RF_DUR='' RF_T0=''
rf_timer_start() { RF_T0=$EPOCHREALTIME; }
rf_timer_stop() {
  local -i s=0
  [[ -n $RF_T0 ]] && s=$(( EPOCHREALTIME - RF_T0 ))
  RF_T0='' RF_STAMP='' RF_DUR=''
  if   (( s >= 3600 )); then RF_DUR="$(( s / 3600 ))h$(( s % 3600 / 60 ))m"
  elif (( s >= 60 ));   then RF_DUR="$(( s / 60 ))m$(( s % 60 ))s"
  elif (( s >= 2 ));    then RF_DUR="${s}s"; fi
  return 0
}
rf_line_finish() {
  [[ $CONTEXT == start ]] || return 0
  if (( $+functions[rf_compact] )); then rf_compact; return 0; fi
  [[ -n $BUFFER ]] || return 0
  (( $+functions[rf_target_sync] )) && rf_target_sync
  RF_STAMP=1; zle reset-prompt
  return 0
}
add-zsh-hook preexec rf_timer_start
add-zsh-hook precmd rf_timer_stop
[[ -o interactive ]] && add-zle-hook-widget line-finish rf_line_finish
EOF
}

# After Enter the prompt is redrawn as one short line; the real one is put back before the command runs
shell_compact_code() { cat <<'EOF'
# compact history: once you press Enter, the prompt shrinks to the time and ❯
rf_compact() {
  (( $+functions[rf_target_sync] )) && rf_target_sync
  (( $+RF_FULL )) || typeset -g RF_FULL="$PROMPT" RF_FULLR="$RPROMPT"
  local d='' x=''
  rf_on took && [[ -n $RF_DUR ]] && d="%F{$RF_AC}took $RF_DUR%f"
  rf_on exit && x="%F{$RF_ER}✘ %?%f${d:+ }"
  # how the previous command ended stays on a line of its own, under its output
  [[ -n $d ]] && d+=$'\n'; [[ -n $x$d ]] && x+="${d:-$'\n'}"
  [[ -n $d || -n $x ]] && d="%(?.$d.$x)"
  rf_on clock && d+="%F{$RF_AC}%D{%H:%M:%S}%f "
  rf_on vpn && { rf_vpn; [[ -n $RF_VPN_LOST ]] && d+="%F{$RF_ER}%B✘ vpn down%b%f "; }
  PROMPT="$d%B%(#.%F{$RF_ER}#.%F{$RF_US}❯)%f%b " RPROMPT=''
  zle reset-prompt
}
rf_uncompact() { (( $+RF_FULL )) && { PROMPT="$RF_FULL" RPROMPT="$RF_FULLR"; unset RF_FULL RF_FULLR; }; return 0; }
autoload -Uz add-zsh-hook
add-zsh-hook preexec rf_uncompact
add-zsh-hook precmd rf_uncompact   # after an empty line no command runs
EOF
}

# settarget/unsettarget, shared by every open terminal
shell_target_code() { cat <<'EOF'
# $TARGET is the same in every terminal: settarget writes it to a small file and each shell reads it
# before running a command. It lives in /run, so it's gone after a reboot or logout — yesterday's
# target never sneaks into today's command. 'settarget --here' keeps it to one terminal.
RF_TFILE="/run/user/${SUDO_UID:-$UID}"
if [[ -d $RF_TFILE ]]; then RF_TFILE+=/redforge-target; else RF_TFILE="$HOME/.cache/redforge-target"; fi
rf_target_ok() { [[ $1 =~ '^[][A-Za-z0-9_.:/][][A-Za-z0-9_.:/%,-]*$' ]]; }
rf_target_sync() {   # RF_TARGET_SHARED = the shared value this shell saw last
  typeset -f rf_engage_sync >/dev/null && rf_engage_sync
  [[ -n ${RF_TARGET_HERE:-} ]] && return 0
  local t=''
  [[ -f $RF_TFILE && -r $RF_TFILE ]] && t="$(<$RF_TFILE)"
  [[ $t == "${RF_TARGET_SHARED:-}" ]] && return 0
  if [[ -z $t ]]; then
    [[ ${TARGET:-} == "$RF_TARGET_SHARED" ]] && unset TARGET
    unset RF_TARGET_SHARED
  elif rf_target_ok "$t"; then export TARGET="$t" RF_TARGET_SHARED="$t"; fi
  return 0
}
settarget() {
  local here=''
  [[ ${1:-} == --here ]] && { here=1; shift; }
  if [[ -z ${1:-} ]]; then rf_target_sync; print -r -- "TARGET=${TARGET:-(not set)}   usage: settarget [--here] <ip|host|range|url>"; return 0; fi
  rf_target_ok "$1" || { print -ru2 -- "settarget: '$1' doesn't look like an IP, host name, range or URL"; return 1; }
  if [[ -z $here && $UID -eq 0 && -n ${SUDO_UID:-} ]]; then here=1; print -r -- "(root shell: set here only — run settarget as your user to set it everywhere)"; fi
  if [[ -n $here ]]; then typeset -g RF_TARGET_HERE=1; export TARGET="$1"; print -r -- "TARGET=$TARGET  (this terminal only)"; return 0; fi
  mkdir -p "${RF_TFILE:h}" && ( umask 077; print -r -- "$1" > "$RF_TFILE.$$" ) && mv -f "$RF_TFILE.$$" "$RF_TFILE" || return 1
  unset RF_TARGET_HERE; export TARGET="$1" RF_TARGET_SHARED="$1"
  typeset -f rf_engage_target >/dev/null && rf_engage_target "$1"
  print -r -- "TARGET=$TARGET  (all terminals, until you log out)"
}
unsettarget() {
  if [[ -n ${RF_TARGET_HERE:-} ]]; then unset RF_TARGET_HERE TARGET RF_TARGET_SHARED; rf_target_sync
  elif [[ $UID -eq 0 && -n ${SUDO_UID:-} ]]; then unset TARGET
  else rm -f "$RF_TFILE"; unset TARGET RF_TARGET_SHARED; typeset -f rf_engage_target >/dev/null && rf_engage_target ""; fi
  return 0
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd rf_target_sync
add-zsh-hook preexec rf_target_sync
rf_target_sync
EOF
}

# prompt_code <style> <theme>  — the zsh code for one style in one theme
# The branch, without running git: a hostile repository's own config can make git run programs. zsh + bash.
prompt_git_code() { cat <<'EOF'
rf_git() {   # sets RF_GIT
  local d="$PWD" g='' h=''; RF_GIT=''
  while [[ ! -e $d/.git ]]; do [[ -n $d ]] || return 0; d="${d%/*}"; done
  g="$d/.git"
  if [[ -f $g ]]; then   # worktrees and submodules: a file that points to the real folder
    IFS= read -r h < "$g"; h="${h#gitdir: }"; [[ $h == /* ]] && g="$h" || g="$d/$h"
  fi
  [[ -f $g/HEAD && -r $g/HEAD ]] || return 0
  h=''; IFS= read -r h < "$g/HEAD"
  if [[ $h == "ref: refs/heads/"* ]]; then h="${h#ref: refs/heads/}"; else h="${h:0:7}"; fi
  h="${h//[^A-Za-z0-9._\/-]/?}"; RF_GIT="${h:0:40}"
}
EOF
}
prompt_code() {
  local style="$1" theme="$2" c
  read -r -a c <<<"${PROMPT_THEME_COLORS[$theme]:-${PROMPT_THEME_COLORS[kali-red]}}"
  # root's own shell: same style, but frame and user in red, so you can't miss who you are
  [ "${RF_ROOT_VARIANT:-false}" = true ] && { c[0]=196; c[1]=196; c[7]=196; c[8]=231; }
  cat <<EOF
# style: $style · theme: $theme   (change with: ./$APP_CMD shell)
# Debian/Parrot's default ~/.zshrc runs 'promptinit; prompt adam1', whose precmd hook would
# overwrite PROMPT before every render — 'prompt off' removes it (no-op on Kali).
autoload -Uz promptinit && promptinit
prompt off 2>/dev/null
setopt PROMPT_SUBST
export VIRTUAL_ENV_DISABLE_PROMPT=1   # the prompt shows the venv itself; avoid "(venv)" twice
typeset -g RF_FR='${c[0]}' RF_US='${c[1]}' RF_HO='${c[2]}' RF_PA='${c[3]}' RF_AC='${c[4]}' RF_SY='${c[5]}' RF_ER='${c[6]}'
typeset -g RF_ABG='${c[7]}' RF_AFG='${c[8]}' RF_BBG='${c[9]}'
RPROMPT=''
RF_SHOW=' $(prompt_shown "$style") '
rf_venv() { [[ -n \${VIRTUAL_ENV:-} ]] && print -rn -- "\${VIRTUAL_ENV:t}"; }
EOF
  shell_vpn_code
  prompt_git_code
  cat <<'EOF'
rf_on() { [[ $RF_SHOW == *" $1 "* ]]; }
rf_parts() {   # reply = kind, color, text, kind, color, text …
  local t; reply=()
  if rf_on vpn; then
    rf_vpn
    if [[ -n $RF_VPN ]]; then reply+=(vpn $RF_US "vpn $RF_VPN")
    elif [[ -n $RF_VPN_LOST ]]; then reply+=(novpn $RF_ER "%B✘ vpn down%b"); fi
  fi
  rf_on client && [[ -n ${ENGAGEMENT:-} ]] && reply+=(client $RF_AC "%B${ENGAGEMENT//\%/%%}%b${RF_REC_ON:+ %F{$RF_ER\}●}")
  rf_on target && [[ -n ${TARGET:-} ]] && reply+=(target $RF_ER "%Btarget ${TARGET//\%/%%}%b")
  rf_on git && { rf_git; [[ -n ${RF_FAKE_GIT:-$RF_GIT} ]] && reply+=(git $RF_AC "⎇ ${RF_FAKE_GIT:-$RF_GIT}"); }
  rf_on venv && { t=$(rf_venv); [[ -n $t ]] && reply+=(venv $RF_AC "${t//\%/%%}"); }
  rf_on took && [[ -n $RF_DUR ]] && reply+=(took $RF_AC "took $RF_DUR")
  return 0
}
EOF
  [[ " $SHELL_EXTRAS_ON " != *" helpers "* ]] && shell_target_wanted "$style" && shell_target_code   # else it's in the extras block
  shell_timing_code
  prompt_hl_code "$theme"
  case "$style" in
    classic) cat <<'EOF'
rf_seg_venv() { local v; rf_on venv && v=$(rf_venv); [[ -n $v ]] && print -rn -- "─%F{$RF_AC}%B${v//\%/%%}%b%F{$RF_FR}─" || print -rn -- "──"; }
rf_seg_end() {
  local s="" k c t; rf_parts
  for k c t in "${reply[@]}"; do [[ $k == venv ]] || s+="-[%F{$c}$t%F{$RF_FR}]"; done
  rf_on exit && s+="%(?..-[%F{$RF_ER}✘ %?%F{$RF_FR}])"
  rf_on clock && [[ -n $RF_STAMP ]] && s+="-[%F{$RF_AC}%D{%H:%M:%S}%F{$RF_FR}]"
  print -rn -- "$s"
}
PROMPT='%F{$RF_FR}┌$(rf_seg_venv)(%F{$RF_US}%B%n%b%F{$RF_SY}💀%F{$RF_HO}%B%m%b%F{$RF_FR})-[%F{$RF_PA}%~%F{$RF_FR}]$(rf_seg_end)
%F{$RF_FR}└─%B%(#.%F{$RF_ER}#.%F{$RF_FR}$)%b%f '
EOF
    ;;
    exegol|report) cat <<'EOF'
rf_seg_mid() {
  local s="" k c t; rf_parts
  for k c t in "${reply[@]}"; do [[ $k == venv ]] && t="($t)"; s+="%F{$c}$t%f "; done
  rf_on exit && s+="%(?..%F{$RF_ER}✘ %?%f )"
  print -rn -- "$s"
}
EOF
      if [ "$style" = exegol ]; then cat <<'EOF'
rf_seg_clock() { rf_on clock && print -rn -- "%F{$RF_AC}[%D{%b %d, %Y - %H:%M:%S (%Z)}]%f "; }
PROMPT='$(rf_seg_clock)%(!.%F{$RF_ER}%Broot%b%f .)%F{$RF_HO}%B%m%b%f $(rf_seg_mid)%F{$RF_PA}%~%f %B%(#.%F{$RF_ER}#.%F{$RF_FR}$)%b%f '
EOF
      else cat <<'EOF'
rf_seg_clock() { rf_on clock && print -rn -- "%F{$RF_AC}[%D{%H:%M:%S}]%f "; }
PROMPT='$(rf_seg_clock)$(rf_seg_mid)%B%(#.%F{$RF_ER}#.%F{$RF_FR}$)%b%f '
[[ -n ${TERM_TITLE:-} ]] && TERM_TITLE=$'\e]0;Terminal\a'   # Kali's default title has your user and host name
EOF
      fi ;;
    hud) cat <<'EOF'
rf_seg_hud() {
  local s="" k c t; rf_parts
  rf_on clock && s="─[%F{$RF_AC}%D{%H:%M:%S}%F{$RF_FR}]"
  for k c t in "${reply[@]}"; do s+="─[%F{$c}$t%F{$RF_FR}]"; done
  print -rn -- "${s:-─}"
}
rf_seg_exit() { rf_on exit && print -rn -- "%(?..─[%F{$RF_ER}✘ %?%F{$RF_FR}])"; }
PROMPT='%F{$RF_FR}┌$(rf_seg_hud)
%F{$RF_FR}└─(%F{$RF_US}%B%n%b%F{$RF_SY}💀%F{$RF_HO}%B%m%b%F{$RF_FR})─[%F{$RF_PA}%~%F{$RF_FR}]$(rf_seg_exit)─%B%(#.%F{$RF_ER}#.%F{$RF_FR}$)%b%f '
EOF
    ;;
    minimal) cat <<'EOF'
rf_seg_venv() { local v; rf_on venv && v=$(rf_venv); [[ -n $v ]] && print -rn -- "%F{$RF_AC}${v//\%/%%}%f "; }
rf_seg_right() {
  local s="" k c t; rf_parts
  rf_on exit && s="%(?..%F{$RF_ER}✘ %? %f)"
  for k c t in "${reply[@]}"; do [[ $k == venv ]] || s+="%F{$c}$t%f "; done
  s+="%F{$RF_FR}%m"
  rf_on clock && { [[ -n $RF_STAMP ]] && s+=" %F{$RF_AC}%D{%H:%M:%S}" || s+=" %F{$RF_AC}%D{%H:%M}"; }
  print -rn -- "$s%f"
}
PROMPT='%(!.%F{$RF_ER}%Broot%b%f .)$(rf_seg_venv)%F{$RF_PA}%B%~%b%f %(?.%F{$RF_US}.%F{$RF_ER})%(#.#.❯)%f '
RPROMPT='$(rf_seg_right)'
EOF
    ;;
    powerline) cat <<'EOF'
# segments: user💀host │ path │ your parts │ ✘ status — each separator takes the previous segment's color
rf_powerline() {
  local rc=$? out="" prev="" k c t; rf_parts
  rf_pl() {  # bg fg text; two blocks with the same background get a thin line between them
    if [[ $prev == $1 ]]; then out+="%F{$RF_FR}"; elif [[ -n $prev ]]; then out+="%K{$1}%F{$prev}"; fi
    out+="%K{$1}%F{$2} $3 "; prev=$1
  }
  rf_pl "$RF_ABG" "$RF_AFG" "%B%n💀%m%b"
  rf_pl "$RF_BBG" "$RF_PA" "%B%~%b"
  for k c t in "${reply[@]}"; do
    case $k in
      client) rf_pl "$RF_AC" 16 "%B${ENGAGEMENT//\%/%%}${RF_REC_ON:+ ●}%b" ;;
      venv) rf_pl "$RF_AC" 16 "%B$t%b" ;;
      took) ;;
      novpn) rf_pl "$RF_ER" 231 "$t" ;;
      *) rf_pl "$RF_BBG" "$c" "$t" ;;
    esac
  done
  rf_on exit && (( rc )) && rf_pl "$RF_ER" 231 "%B✘ $rc%b"
  rf_on took && [[ -n $RF_DUR ]]   && rf_pl "$RF_BBG" "$RF_AC" "took $RF_DUR"
  rf_on clock && [[ -n $RF_STAMP ]] && rf_pl "$RF_BBG" "$RF_PA" '%D{%H:%M:%S}'
  print -rn -- "$out%k%F{$prev}%f"
}
PROMPT='$(rf_powerline)
%(?.%F{$RF_US}.%F{$RF_ER})%B%(#.#.❯)%b%f '
EOF
    ;;
    starship) cat <<'EOF'
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"
EOF
    ;;
  esac
}

# prompt_render <style> <theme> <scenario>  — the prompt as your terminal will draw it
#   scenarios: idle (nothing special) · busy (venv active, last command failed, VPN up, target set) · down (busy, but the VPN dropped)
declare -A _RF_PREVIEW=()
prompt_render() {
  local style="$1" theme="$2" scen="${3:-idle}" key out code
  key="$1|$2|${3:-idle}|${STARSHIP_PRESET}|$(prompt_shown "$1")|${PROMPT_THEME_COLORS[$2]:-}"
  [ -n "${_RF_PREVIEW[$key]:-}" ] && { printf '%s' "${_RF_PREVIEW[$key]}"; return; }
  if [ "$style" = starship ]; then
    out="$(starship_render "$scen" "$theme")"
    command -v zsh >/dev/null 2>&1 && command -v starship >/dev/null 2>&1 && out+="$(RF_SAMPLE="$(prompt_hl_sample "$theme" "$scen")" zsh -f -c 'print -nP -- "$RF_SAMPLE"' 2>/dev/null)"
  elif ! command -v zsh >/dev/null 2>&1; then
    out="(zsh isn't installed yet — it is installed when you apply)"
  else
    code="$(prompt_code "$style" "$theme")"
    out="$(cd "$HOME" 2>/dev/null && TERM=xterm-256color RF_CODE="$code" RF_SCEN="$scen" RF_SAMPLE="$(prompt_hl_sample "$theme" "$scen")" zsh -f -c '
      emulate -L zsh; eval "$RF_CODE"; RF_VFILE=/dev/null   # a preview neither remembers a VPN nor warns
      local rc=0 l r; unset ENGAGEMENT TARGET RF_REC_ON
      if [[ $RF_SCEN != idle ]]; then VIRTUAL_ENV=$HOME/.venv RF_FAKE_TUN=10.10.14.7 TARGET=10.129.2.5 RF_DUR=42s ENGAGEMENT=acme RF_FAKE_GIT=main; mkdir -p /tmp/engagements/acme 2>/dev/null; cd /tmp/engagements/acme 2>/dev/null; rc=1; fi
      [[ $RF_SCEN == down ]] && rf_vpn() { RF_VPN= RF_VPN_LOST=1 }
      l=$( (exit $rc); print -P -- "$PROMPT"); r=$( (exit $rc); print -P -- "$RPROMPT")
      l+=$(print -nP -- "$RF_SAMPLE")
      [[ -n $RPROMPT ]] && l+="   ${r}"
      print -r -- "$l"' 2>/dev/null)"
  fi
  _RF_PREVIEW[$key]="$out"
  printf '%s' "$out"
}

# A Starship config in the colors of a RedForge theme: two lines, user💀host │ path │ git │ venv │ duration │ ✘ status … time
starship_theme_toml() {
  local c; read -r -a c <<<"${PROMPT_THEME_COLORS[${1:-kali-red}]:-${PROMPT_THEME_COLORS[kali-red]}}"
  local fr="${c[0]}" us="${c[1]}" pa="${c[3]}" ac="${c[4]}" er="${c[6]}" abg="${c[7]}" afg="${c[8]}" bbg="${c[9]}"
  local p mods="" fill="" t=""
  for p in vpn client target git venv took exit; do
    prompt_shows "$p" starship || continue
    case "$p" in
      vpn) mods+='${custom.vpn}${custom.vpndown}' ;; client) mods+='${env_var.ENGAGEMENT}' ;; target) mods+='${env_var.TARGET}' ;;
      git) mods+='$git_branch$git_status' ;; venv) mods+='$python' ;; took) mods+='$cmd_duration' ;; exit) mods+='$status' ;;
    esac
  done
  prompt_shows clock starship && { fill='$fill'; t='$time'; }
  cat <<EOF
# RedForge theme '${1:-kali-red}' for Starship — regenerate with: ./${APP_CMD} shell
add_newline = true
format = """
[ ](bg:$abg)\$username[💀](bold fg:$afg bg:$abg)\$hostname[](fg:$abg bg:$bbg)\$directory[](fg:$bbg)\
${mods}${fill}${t}
\$character"""

[username]
show_always = true
style_user = "bold fg:$afg bg:$abg"
style_root = "bold fg:231 bg:196"
format = "[\$user](\$style)"

[hostname]
ssh_only = false
style = "bold fg:$afg bg:$abg"
format = "[\$hostname ](\$style)"

[directory]
style = "bold fg:$pa bg:$bbg"
format = "[ \$path ](\$style)[\$read_only](bold fg:$er bg:$bbg)"
truncation_length = 4
truncation_symbol = "…/"
read_only = "🔒 "

[custom.vpn]
command = '''
[ -z "\$RF_FAKE_DOWN" ] || exit 0
[ -z "\$RF_FAKE_TUN" ] || { echo "\$RF_FAKE_TUN"; exit; }
ip=\$(ip -4 -o addr show 2>/dev/null | awk '\$2 ~ /^(tun|wg)/ {split(\$4, s, "/"); print s[1]; exit}')
[ -n "\$ip" ] || exit 0
echo "\$ip"
$(shell_vpn_sh)
[ "\$s" = "\$b" ] || { mkdir -p "\${f%/*}" && echo "\$b" > "\$f"; } 2>/dev/null
exit 0
'''
when = true
shell = ["sh"]
style = "fg:$us"
format = "( [vpn \$output](\$style))"

[custom.vpndown]
command = '''
[ -z "\$RF_FAKE_DOWN" ] || { echo "✘ vpn down"; exit; }
[ -z "\$RF_FAKE_TUN" ] || exit 0
$(shell_vpn_sh)
[ -n "\$s" ] && [ "\$s" = "\$b" ] || exit 0
ip -4 -o addr show 2>/dev/null | awk '\$2 ~ /^(tun|wg)/ {f = 1} END {if (!f) print "✘ vpn down"}'
'''
when = true
shell = ["sh"]
style = "bold fg:$er"
format = "( [\$output](\$style))"

[env_var.ENGAGEMENT]
style = "bold fg:$ac"
format = "( [\$env_value](\$style))"

[env_var.TARGET]
style = "bold fg:$er"
format = "( [target \$env_value](\$style))"

[git_branch]
symbol = "⎇ "
style = "bold fg:$ac"
format = " [\$symbol\$branch](\$style)"

[git_status]
style = "bold fg:$er"
format = "[ \$all_status\$ahead_behind](\$style)"

[python]
style = "bold fg:$ac"
format = " [(\$virtualenv)](\$style)"
detect_extensions = []
detect_files = []

[cmd_duration]
min_time = 2000
style = "fg:$ac"
format = " [⏱ \$duration](\$style)"

[status]
disabled = false
style = "bold fg:$er"
format = " [✘ \$status](\$style)"

[fill]
symbol = " "

[time]
disabled = false
time_format = "%H:%M:%S"
style = "fg:$fr"
format = "[\$time](\$style)"

[character]
success_symbol = "[❯](bold fg:$us)"
error_symbol = "[❯](bold fg:$er)"
EOF
}

# starship_config <preset> <theme>  — the config text for a preset ("redforge" = from the theme)
starship_config() {
  if [ "$1" = redforge ]; then starship_theme_toml "$2"; else starship preset "$1" 2>/dev/null; fi
}

starship_render() {
  local scen="$1" theme="${2:-$PROMPT_THEME}" tmp out
  if ! command -v starship >/dev/null 2>&1; then
    echo "(Starship isn't installed — RedForge offers to install it so this preview can be drawn)"; return
  fi
  tmp="$(mktemp)"
  starship_config "$STARSHIP_PRESET" "$theme" > "$tmp"
  if [ "$scen" != idle ]; then
    mkdir -p /tmp/engagements/acme 2>/dev/null
    out="$(cd /tmp/engagements/acme && VIRTUAL_ENV="$HOME/.venv" TARGET=10.129.2.5 ENGAGEMENT=acme RF_FAKE_TUN=10.10.14.7 RF_FAKE_DOWN="$([ "$scen" = down ] && echo 1)" STARSHIP_CONFIG="$tmp" STARSHIP_SHELL="" starship prompt --status 1 --cmd-duration 4200 --terminal-width 100 2>/dev/null)"
  else
    out="$(cd "$HOME" && env -u TARGET -u ENGAGEMENT STARSHIP_CONFIG="$tmp" STARSHIP_SHELL="" starship prompt --status 0 --terminal-width 100 2>/dev/null)"
  fi
  rm -f "$tmp"
  printf '%s' "$out" | sed '/^[[:space:]]*$/d'
}

# Starship and the Powerline/Nerd glyph fonts are needed to SEE those styles; offer them (apt).
# Asked even in --dry-run: installing them doesn't touch ~/.zshrc. Returns 1 if still missing.
rf_font_has() { command -v fc-list >/dev/null 2>&1 && [ -n "$(fc-list ":charset=$1" 2>/dev/null | head -1)" ]; }
rf_has_glyph_font() { rf_font_has e0b0; }   # Powerline arrows
rf_has_nerd_font()  { rf_font_has e606; }   # a Nerd-only glyph (Seti-UI); Font Awesome or Material Icons alone do not count
shell_preview_deps() {  # <starship|powerline>
  local need=() a
  [ "$1" = starship ] && ! command -v starship >/dev/null 2>&1 && need+=(starship)
  rf_has_glyph_font || need+=(fonts-powerline)
  [ "$1" = starship ] && ! rf_has_nerd_font && need+=(fonts-nerd-symbols)
  [ "${#need[@]}" -gt 0 ] || return 0
  if [ "${ASSUME_YES:-false}" != true ]; then
    [ -t 0 ] || { note "To preview this style install: sudo apt install ${need[*]}"; return 1; }
    read -rp "$(echo -e "${CYAN}?${NC} To show ${1^} properly, install ${need[*]} (apt; your ~/.zshrc is not changed)? [Y/n]: ")" a
    [[ "$a" =~ ^[Nn]$ ]] && return 1
  fi
  local DRY_RUN=false
  tc_apt_need "${need[@]}"
  fc-cache -f >/dev/null 2>&1 || true
  [ "$1" != starship ] || command -v starship >/dev/null 2>&1
}

# The picker header runs in a subshell, so fill the preview cache first (keeps ↑↓ instant)
prompt_warm() {  # <style|theme|starship> <values...>
  local kind="$1" v; shift
  for v in "$@"; do
    case "$kind" in
      style)    prompt_render "$v" "$PROMPT_THEME" idle >/dev/null; prompt_render "$v" "$PROMPT_THEME" busy >/dev/null ;;
      theme)    prompt_render "$PROMPT_STYLE" "$v" idle >/dev/null; prompt_render "$PROMPT_STYLE" "$v" busy >/dev/null ;;
      starship) STARSHIP_PRESET="${v%%:*}"; prompt_render starship "${v#*:}" idle >/dev/null; prompt_render starship "${v#*:}" busy >/dev/null ;;
    esac
  done
}

# Header for the pickers: a framed live preview of the highlighted choice
_RF_PV_STYLE=""; _RF_PV_THEME=""; _RF_SLOT=0
ui_header_prompt_preview() {
  local style="$_RF_PV_STYLE" theme="$_RF_PV_THEME" v="${UI_VAL[$UI_CUR]:-}"
  case "$UI_PICKER" in
    style)    style="$v" ;;
    theme)    theme="$v" ;;
    starship) STARSHIP_PRESET="${v%%:*}"; theme="${v#*:}" ;;
    show)     shell_show_from_ticks ;;
    color)    [ -z "$v" ] || custom_theme_slot "$_RF_SLOT" "$v" ;;
  esac
  if [ "$theme" = __edit ]; then theme="$PROMPT_THEME"; [ -z "$CUSTOM_BASE" ] || theme=custom; fi
  echo -e "${BRAND}${BOLD}  ▌ ${APP_NAME^^}${NC}  ${DIM}shell prompt — live preview${NC}"
  if [ "$UI_PICKER:$v" = extras:compact ]; then
    echo -e "  ${DIM}┌─ compact history: old prompts on one line, the current one in full ───${NC}"
    { preview_compact "$style" "$theme"; prompt_render "$style" "$theme" idle; } | sed 's/^/  │ /'; echo
    echo -e "  ${DIM}└─────────────────────────────────────────────────────────────────────${NC}"
    return
  fi
  echo -e "  ${DIM}┌─ normal ────────────────────────────────────────────────────────────${NC}"
  prompt_render "$style" "$theme" idle | sed 's/^/  │ /'; echo
  case "$UI_PICKER:$v" in
    show:vpn)
      echo -e "  ${DIM}├─ when the VPN drops ──────────────────────────────────────────────────${NC}"
      preview_vpn_down "$style" "$theme" | sed 's/^/  │ /'; echo ;;
    extras:toolcolors)
      echo -e "  ${DIM}├─ matching colors ─────────────────────────────────────────────────────${NC}"
      preview_toolcolors "$theme" | sed 's/^/  │ /' ;;
    *)
      echo -e "  ${DIM}├─ client, target, VPN and venv active · last command failed ───────────${NC}"
      prompt_render "$style" "$theme" busy | sed 's/^/  │ /'; echo ;;
  esac
  echo -e "  ${DIM}└─────────────────────────────────────────────────────────────────────${NC}"
}

# plain enough for both zsh and bash
shell_helpers_code() { cat <<'EOF'
# pentest helpers
myip()  { ip -4 -o addr show | awk '$2 != "lo" {split($4, s, "/"); printf "%-10s %s\n", $2, s[1]}'; }
tunip() { ip -4 -o addr show 2>/dev/null | awk '$2 ~ /^(tun|wg)/ {split($4, s, "/"); print s[1]; exit}'; }
serve()  { local p="${1:-8000}"; echo "serving $PWD on http://$(tunip || hostname -I | awk '{print $1}'):$p/"; python3 -m http.server "$p"; }
listen() { local p="${1:-4444}"; if command -v rlwrap >/dev/null; then rlwrap -cAr nc -lvnp "$p"; else nc -lvnp "$p"; fi; }
EOF
}
shell_eza_code() { cat <<'EOF'
if command -v eza >/dev/null; then
  alias ls='eza --group-directories-first'
  alias ll='eza -l --group-directories-first --git --time-style=long-iso'
  alias la='eza -la --group-directories-first --git --time-style=long-iso'
  alias lt='eza --tree --level=2'
fi
command -v batcat >/dev/null && { command -v bat >/dev/null || alias bat='batcat'; }   # Debian names it batcat
EOF
}
shell_extras_code() {
  local e
  for e in $SHELL_EXTRAS_ON; do
    case "$e" in
      helpers) shell_helpers_code
        shell_target_code
      ;;
      safehist) shell_safehist_code zsh ;;
      compact) shell_compact_code ;;
      toolcolors) shell_toolcolors_code zsh ;;
      zoxide) echo 'command -v zoxide >/dev/null && eval "$(zoxide init zsh)"' ;;
      eza) shell_eza_code ;;
      atuin) echo 'command -v atuin >/dev/null && eval "$(atuin init zsh --disable-up-arrow)"' ;;
    esac
  done
  # last: a recorded terminal starts at the end of it
  if shell_engage_on; then shell_engage_code zsh; shell_engage_tail zsh; fi
}

# Remove any managed prompt/history block, current or legacy (older script names wrote
# pimpmypentest-* / pentestkit-* markers), so a new choice never stacks on an old one.
shell_strip_legacy() {  # file — written through, so a symlinked ~/.zshrc (dotfiles repo) stays a symlink
  local f="$1" tmp rc
  tmp="$(mktemp)" || return 1
  awk '
    { l[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (l[i] ~ /^# (pimpmypentest|pentestkit|redforge)-(exegol-prompt|prompt|history-tuning|extras|bash|tmux|pwsh)-start[ \t]*$/) {
          s = l[i]; sub(/[ \t]+$/, "", s); e = s; sub(/-start$/, "-end", e)
          for (j = i + 1; j <= NR && index(l[j], s) != 1 && index(l[j], e) != 1; j++);
          if (j <= NR && index(l[j], e) == 1) { if (n && out[n] == "") n--; i = j; continue }
          bad = 1   # no end marker: never guess how much of the file is ours
        }
        out[++n] = l[i]
      }
      for (i = 1; i <= n; i++) print out[i]
      exit bad ? 3 : 0
    }' "$f" > "$tmp"; rc=$?
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ]; then cmp -s "$tmp" "$f" || cat "$tmp" > "$f"; fi
  rm -f "$tmp"
  [ "$rc" -eq 3 ] && warn "$f has a RedForge '-start' line without its '-end' line. That part was left alone — remove it by hand."
  return 0
}
shell_has_legacy() { grep -qE '^# (pimpmypentest|pentestkit)-[a-z-]+-start' "$1" 2>/dev/null; }

# Turn off extras whose tool didn't get installed, so the summary, ~/.zshrc and shell.conf only
# list what really works (atuin, for one, comes and goes in Kali's repos).
shell_drop_missing_extras() {
  [ "$DRY_RUN" = true ] && return 0
  local e keep=""
  for e in $SHELL_EXTRAS_ON; do
    case "$e" in
      engage) command -v python3 >/dev/null 2>&1 || { warn "The engagement tools need python3 — skipping that extra."; continue; } ;;
      zoxide|eza|atuin)
        if ! command -v "$e" >/dev/null 2>&1; then
          if apt_available "$e"; then warn "$e didn't install — skipping that extra. Try again with: ./${APP_CMD} shell"
          else warn "$e isn't available in this distro's apt repos — skipping that extra."; fi
          continue
        fi ;;
    esac
    keep+="${keep:+ }$e"
  done
  SHELL_EXTRAS_ON="$keep"
}

# Install whatever the chosen style and extras need (apt; Starship from apt when the distro has it)
shell_need_packages() {
  local e pk=()
  for e in $SHELL_EXTRAS_ON; do read -ra _x <<<"${SHELL_EXTRA_PKGS[$e]:-}"; pk+=("${_x[@]}"); done
  for e in $SHELL_ALSO; do command -v "${SHELL_ALSO_CMD[$e]}" >/dev/null 2>&1 || pk+=("${SHELL_ALSO_PKG[$e]}"); done
  [ "$PROMPT_STYLE" = starship ] && pk+=(starship)
  case "$PROMPT_STYLE" in starship|powerline) rf_has_glyph_font || pk+=(fonts-powerline) ;; esac
  [ "$PROMPT_STYLE" = starship ] && [ "$STARSHIP_PRESET" != redforge ] && ! rf_has_nerd_font && pk+=(fonts-nerd-symbols)
  [ "${#pk[@]}" -gt 0 ] || return 0
  tc_apt_need "${pk[@]}"
  shell_drop_missing_extras
  if [ "$PROMPT_STYLE" = starship ] && ! command -v starship >/dev/null 2>&1 && [ "$DRY_RUN" != true ]; then
    warn "Starship isn't in this distro's apt repos — keeping the Classic prompt instead."
    PROMPT_STYLE=classic
  fi
}

starship_label() { [ "$STARSHIP_PRESET" = redforge ] && echo "theme ${PROMPT_THEME}" || echo "preset ${STARSHIP_PRESET}"; }

# Write the prompt (+ extras + starship preset) into ~/.zshrc. Assumes preflight_shell already ran.
shell_apply_prompt() {
  local zshrc="$HOME/.zshrc"
  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would write prompt style '${PROMPT_STYLE}'$([ "$PROMPT_STYLE" = starship ] && echo " ($(starship_label))" || echo " in theme '${PROMPT_THEME}'") and extras [${SHELL_EXTRAS_ON:-none}] to ~/.zshrc (backup first; old prompt blocks removed)"
    return 0
  fi
  [ -f "$zshrc" ] || touch "$zshrc"
  # zsh -n exits 1 without a message for some valid files (e.g. ending in "! cmd"): only a real
  # error message counts, and it's only ours if the file parsed before this change.
  local parsed_before=false
  [ -z "$(zsh -n "$zshrc" 2>&1)" ] && parsed_before=true
  shell_engage_install || { error "Couldn't write $(shell_engage_file)."; return 1; }
  shell_bat_apply
  shell_has_legacy "$zshrc" && info "Replacing prompt/history blocks written by an older version of this script"
  shell_strip_legacy "$zshrc"
  if [ "$PROMPT_STYLE" = starship ] && command -v starship >/dev/null 2>&1; then
    mkdir -p "$HOME/.config"
    [ -f "$HOME/.config/starship.toml" ] && cp -p "$HOME/.config/starship.toml" "$HOME/.config/starship.toml.bak.$(date +%s)"
    if starship_config "$STARSHIP_PRESET" "$PROMPT_THEME" > "$HOME/.config/starship.toml.new" && [ -s "$HOME/.config/starship.toml.new" ]; then
      mv -f "$HOME/.config/starship.toml.new" "$HOME/.config/starship.toml"
      info "Starship config ($(starship_label)) → ~/.config/starship.toml"
    else
      rm -f "$HOME/.config/starship.toml.new"; warn "Couldn't generate the Starship config for '${STARSHIP_PRESET}'."
    fi
  fi
  { echo ""; echo "# redforge-history-tuning-start"; shell_history_code; echo "# redforge-history-tuning-end"; } >> "$zshrc"
  { echo ""; echo "# redforge-prompt-start"; prompt_code "$PROMPT_STYLE" "$PROMPT_THEME"; echo "# redforge-prompt-end"; } >> "$zshrc"
  if [ -n "$SHELL_EXTRAS_ON" ]; then
    { echo ""; echo "# redforge-extras-start"; shell_extras_code; echo "# redforge-extras-end"; } >> "$zshrc"
  fi
  shell_conf_save
  info "Prompt: ${PROMPT_STYLE_LABEL[$PROMPT_STYLE]%% —*}$([ "$PROMPT_STYLE" = starship ] && echo " · $(starship_label)" || echo " · theme ${PROMPT_THEME}")$([ -n "$SHELL_EXTRAS_ON" ] && echo " · extras: ${SHELL_EXTRAS_ON}")"
  # a syntax error here would break every new terminal — check before leaving
  local perr
  perr="$(zsh -n "$zshrc" 2>&1)"
  if [ -n "$perr" ]; then
    if [ "$parsed_before" != true ]; then
      warn "zsh -n already reported a problem in ~/.zshrc before this change (not from RedForge) — left as is:"
      printf '%s\n' "$perr" | head -3 | sed 's/^/      /'
      return 0
    fi
    error "$HOME/.zshrc doesn't parse after the change — restoring the backup."
    printf '%s\n' "$perr" | head -5 | sed 's/^/      /'
    cp -p "$zshrc" "${zshrc}.failed" 2>/dev/null && note "The version that failed is kept as ~/.zshrc.failed"
    cmd_shell_restore_latest
    return 1
  fi
}

shell_history_code() { cat <<'EOF'
HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt EXTENDED_HISTORY       # store timestamps
setopt INC_APPEND_HISTORY     # write to history file immediately, not just on shell exit
setopt SHARE_HISTORY          # share history across all open terminal sessions
setopt HIST_IGNORE_ALL_DUPS   # a re-run command moves to the end instead of duplicating
setopt HIST_FIND_NO_DUPS      # skip duplicates when searching (Ctrl+R)
setopt HIST_REDUCE_BLANKS     # trim extra whitespace before saving
setopt HIST_FCNTL_LOCK        # proper file locking, so parallel shells don't corrupt the file
setopt HIST_IGNORE_SPACE      # commands starting with a space aren't saved (quick throwaway commands)
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
EOF
}

cmd_shell_restore_latest() {
  local b; b="$(find "$HOME" -maxdepth 1 -name ".zshrc.bak.*" -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2-)"
  [ -n "$b" ] && cp -p "$b" "$HOME/.zshrc" && warn "Restored ~/.zshrc from $(basename "$b")."
}

# ── terminal background (QTerminal, Kali's default terminal) ─────────────────────────
# Kali ships QTerminal with the Kali-Dark scheme: a grey-blue background at 95% opacity plus 5%
# terminal transparency, so the wallpaper shows through. RedForge can swap it for a solid dark
# background tinted to each prompt theme (RedForge-<Theme>), pure black, and choose how
# see-through it is — or put Kali's back. Schemes go next to QTerminal's own (needs sudo).
# The 16-color palette is the same readable set for every theme (the stock dark blue is hard to
# read on near-black). QTerminal saves its settings when it closes, so while it's open the change
# is queued and written the moment the last QTerminal window closes.
QTERM_SCHEME_NAME="RedForge-Matrix"   # kept: the name earlier versions installed for matrix
QTERM_INI="$HOME/.config/qterminal.org/qterminal.ini"
TERM_PREV="$HOME/.config/redforge/terminal.prev"
TERM_PIDF="$HOME/.config/redforge/qterminal-pending.pid"
declare -A TERM_BG=( [kali-red]="22,10,12" [red-team]="20,6,8" [blood]="16,4,4" [matrix]="0,0,0"
  [blue-team]="6,12,26" [purple-team]="16,8,26" [cyberpunk]="14,4,24" [ghost]="14,14,16"
  [dracula]="40,42,54" [tokyo-night]="26,27,38" [black]="0,0,0" )
declare -A TERM_FG=( [kali-red]="230,230,230" [red-team]="235,230,230" [blood]="235,225,225" [matrix]="200,240,200"
  [blue-team]="220,230,245" [purple-team]="230,225,245" [cyberpunk]="235,235,255" [ghost]="225,225,225"
  [dracula]="248,248,242" [tokyo-night]="192,202,245" [black]="220,220,220" )
qterm_scheme_dir() { local d; for d in /usr/share/qtermwidget6/color-schemes /usr/share/qtermwidget5/color-schemes; do [ -d "$d" ] && { echo "$d"; return 0; }; done; return 1; }
term_scheme_name() {  # theme|black → RedForge-<Name>
  case "$1" in matrix) echo "$QTERM_SCHEME_NAME" ;; *) echo "RedForge-$(sed -E 's/(^|-)([a-z])/\1\u\2/g' <<<"$1")" ;; esac
}
qterm_scheme_text() {  # theme|black
  local bg="${TERM_BG[$1]}" fg="${TERM_FG[$1]}" c0i="110,110,110" n
  [ "$1" = matrix ] && c0i="100,110,100"
  n="$(term_scheme_name "$1")"; n="${n#RedForge-}"
  printf '[General]\nDescription=RedForge %s\nBlur=false\nOpacity=1\n\n' "${n//-/ }"
  printf '[Background]\nColor=%s\n\n[BackgroundIntense]\nColor=%s\n\n' "$bg" "$bg"
  printf '[Foreground]\nColor=%s\n\n[ForegroundIntense]\nColor=235,255,235\n\n' "$fg"
  printf '[Color0]\nColor=0,0,0\n\n[Color0Intense]\nColor=%s\n\n' "$c0i"
  printf '[Color%s]\nColor=%s\n\n[Color%sIntense]\nColor=%s\n\n' \
    1 255,60,60 1 255,100,100   2 0,215,0 2 0,255,70     3 255,215,0 3 255,255,95 \
    4 80,150,255 4 120,180,255  5 215,95,215 5 255,135,255 6 0,215,215 6 95,255,255
  printf '[Color7]\nColor=208,208,208\n\n[Color7Intense]\nColor=255,255,255\n'
}
qterm_matrix_scheme() { qterm_scheme_text matrix; }
qterm_ini_get() { [ -f "$QTERM_INI" ] && awk -F= -v k="$1" '/^\[/{g=($0=="[General]")} g&&$1==k{sub(/^[^=]*=/,"");print;exit}' "$QTERM_INI"; }
qterm_ini_set() {  # file key value — inside [General]; added after the header when missing
  local t; t="$(mktemp)" || return 1
  awk -v k="$2" -v v="$3" '
    /^\[/ { if (g && !done) { print k "=" v; done=1 } g=($0=="[General]") }
    g && index($0, k "=")==1 { if (!done) print k "=" v; done=1; next }
    { print }
    END { if (!done) { if (!seen) print "[General]"; print k "=" v } }
    /^\[General\]$/ { seen=1 }' "$1" > "$t" && cat "$t" > "$1"
  rm -f "$t"
}
term_install_scheme() {  # theme|black — writes the .colorscheme file (sudo) unless it's current
  local dir file
  dir="$(qterm_scheme_dir)" || { warn "QTerminal's color-scheme folder wasn't found — set the background in QTerminal's preferences."; return 1; }
  file="$dir/$(term_scheme_name "$1").colorscheme"
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would install the $(term_scheme_name "$1") QTerminal scheme (background ${TERM_BG[$1]}) to $file"; return 0; fi
  cmp -s <(qterm_scheme_text "$1") "$file" 2>/dev/null && return 0
  ensure_sudo
  if qterm_scheme_text "$1" | sudo tee "$file" >/dev/null 2>&1; then
    info "QTerminal color scheme '$(term_scheme_name "$1")' installed"
  else
    warn "Couldn't install the $(term_scheme_name "$1") QTerminal scheme (needs sudo)."; return 1
  fi
}
term_set() {  # scheme transparency — switch QTerminal now, or as soon as it closes
  local sc="$1" tr="$2" cs ct
  [ -f "$QTERM_INI" ] || [ "$DRY_RUN" = true ] || { mkdir -p "$(dirname "$QTERM_INI")"; printf '[General]\n' > "$QTERM_INI"; }
  cs="$(qterm_ini_get colorScheme)"; ct="$(qterm_ini_get TerminalTransparency)"
  if [ "$cs" = "$sc" ] && [ "${ct:-0}" = "$tr" ] && [ ! -f "$TERM_PIDF" ]; then info "QTerminal already uses $sc at ${tr}% transparency."; return 0; fi
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would set QTerminal: colorScheme=$sc, TerminalTransparency=$tr (backup of qterminal.ini first)"; return 0; fi
  mkdir -p "$(dirname "$TERM_PREV")"
  [ -s "$TERM_PREV" ] || [[ "${cs:-}" == RedForge-* ]] || printf 'colorScheme=%s\nTerminalTransparency=%s\n' "${cs:-Kali-Dark}" "${ct:-5}" > "$TERM_PREV"
  [ -f "$TERM_PIDF" ] && { kill "$(cat "$TERM_PIDF")" 2>/dev/null; rm -f "$TERM_PIDF"; }
  if pgrep -u "$(id -u)" -x qterminal >/dev/null 2>&1; then
    # a running QTerminal writes its settings back when it closes — write ours right after that
    setsid -f bash -c "$(declare -f qterm_ini_set)"'
      echo $$ > "$1"
      while pgrep -u "$(id -u)" -x qterminal >/dev/null 2>&1; do sleep 1; done
      sleep 1; cp -p "$2" "$2.bak.$(date +%s)"
      qterm_ini_set "$2" colorScheme "$3"; qterm_ini_set "$2" TerminalTransparency "$4"
      rm -f "$1"' _ "$TERM_PIDF" "$QTERM_INI" "$sc" "$tr" >/dev/null 2>&1 </dev/null
    info "Saved: QTerminal switches to $sc (${tr}% transparency) when you close every QTerminal window."
    note "Close all QTerminal windows and open a new one to see it. Want it right now in this window?"
    note "Right-click → Preferences → Appearance → Color scheme: $sc · Terminal transparency: ${tr}%"
  else
    cp -p "$QTERM_INI" "${QTERM_INI}.bak.$(date +%s)"
    qterm_ini_set "$QTERM_INI" colorScheme "$sc"; qterm_ini_set "$QTERM_INI" TerminalTransparency "$tr"
    info "QTerminal set to $sc, ${tr}% transparency (previous settings backed up next to qterminal.ini)"
  fi
}
cmd_terminal() {  # [theme|black|kali|<theme>] [--transparency 0-100]
  local what=theme tr="" a key
  while [ $# -gt 0 ]; do
    a="$1"; shift
    case "$a" in
      --transparency|-t) [[ "${1:-}" =~ ^([0-9]|[1-9][0-9]|100)$ ]] || { error "--transparency takes 0-100 (0 = solid)."; return 1; }; tr="$1"; shift ;;
      theme|black|kali|default) what="$a" ;;
      *) [ -n "${TERM_BG[$a]:-}" ] || { error "Usage: ./${APP_CMD} terminal [theme|black|kali|<theme>] [--transparency 0-100]   themes: ${PROMPT_THEMES[*]}"; return 1; }; what="$a" ;;
    esac
  done
  command -v qterminal >/dev/null 2>&1 || { warn "QTerminal isn't installed — this sets QTerminal's background (Kali's default terminal). Other terminals: use their preferences."; return 1; }
  case "$what" in
    kali|default)
      section "Terminal background — Kali default"
      local sc=Kali-Dark t=5
      [ -s "$TERM_PREV" ] && { sc="$(sed -n 's/^colorScheme=//p' "$TERM_PREV")"; t="$(sed -n 's/^TerminalTransparency=//p' "$TERM_PREV")"; }
      term_set "${sc:-Kali-Dark}" "${tr:-${t:-5}}" && { [ "$DRY_RUN" = true ] || rm -f "$TERM_PREV"; }
      return ;;
    theme) shell_conf_load; key="${PROMPT_THEME:-kali-red}" ;;
    *) key="$what" ;;
  esac
  section "Terminal background — $(term_scheme_name "$key")"
  echo -e "  ${DIM}Background${NC}  rgb(${TERM_BG[$key]})   ${DIM}Text${NC}  rgb(${TERM_FG[$key]})   ${DIM}Transparency${NC}  ${tr:-0}%"
  term_install_scheme "$key" || return 1
  term_set "$(term_scheme_name "$key")" "${tr:-0}"
}
shell_terminal_scheme() {  # after 'shell': keep a RedForge terminal background in step with the theme
  local cur tr
  command -v qterminal >/dev/null 2>&1 || { [ "$PROMPT_THEME" = matrix ] && note "Matrix looks best on a pure black terminal background — set it in your terminal's preferences."; return 0; }
  cur="$(qterm_ini_get colorScheme)"; tr="$(qterm_ini_get TerminalTransparency)"
  if [[ "$cur" == RedForge-* && "$cur" != RedForge-Black ]]; then
    term_install_scheme "$PROMPT_THEME" && term_set "$(term_scheme_name "$PROMPT_THEME")" "${tr:-0}"
  elif [ "$PROMPT_THEME" = matrix ] && [ "$cur" != RedForge-Black ]; then
    term_install_scheme matrix && term_set "$QTERM_SCHEME_NAME" 0
  else
    note "Terminal background: match it to the '$PROMPT_THEME' theme with ./${APP_CMD} terminal (menu: Terminal background)."
  fi
}
term_menu_ui() {
  local start="" v t cur tr
  while true; do
    shell_conf_load; cur="$(qterm_ini_get colorScheme)"; tr="$(qterm_ini_get TerminalTransparency)"
    ui_reset
    UI_HDRFN=ui_header_main; UI_TITLE="Terminal background — now ${cur:-default} · ${tr:-0}% see-through"
    ui_head "BACKGROUND"
    ui_item "Match my shell theme" theme "A solid dark background tinted to your prompt theme ('${PROMPT_THEME}'), with readable colors. Changes again automatically when you pick another theme in 'Shell'." "$PROMPT_THEME" "$DIM"
    ui_item "Pure black" black "Solid black behind the text — highest contrast, nothing shows through." "" ""
    ui_item "Kali default (see-through grey)" kali "Back to what you had before RedForge changed it (Kali-Dark, 5% transparency)." "" ""
    ui_head "ANY THEME'S TINT"
    for t in "${PROMPT_THEMES[@]}"; do
      ui_item "$t" "$t" "Background rgb(${TERM_BG[$t]}), text rgb(${TERM_FG[$t]})." "$([ "$cur" = "$(term_scheme_name "$t")" ] && echo current)" "$GREEN"
    done
    ui_item "Back" back "" "" ""
    UI_HINT="↑↓ move · enter choose · esc back"; UI_START="$start"
    ui_run
    [ "$UI_RET" = enter ] || return 0
    start="$UI_PICK"; v="${UI_VAL[$UI_PICK]}"
    case "$v" in
      back) return 0 ;;
      kali) clear 2>/dev/null || true; cmd_terminal kali; pauseenter ;;
      *) term_pick_transparency || continue
         clear 2>/dev/null || true; cmd_terminal "$v" --transparency "$WP_ANS"; pauseenter ;;
    esac
  done
}
term_pick_transparency() {  # sets WP_ANS to 0/10/20/35
  local o n l d
  ui_reset; UI_HDRFN=ui_header_main; UI_TITLE="How see-through?"
  ui_head "TRANSPARENCY"
  for o in "0|Solid|Nothing shows through — easiest to read." "10|Slightly see-through|A hint of the wallpaper behind the text." "20|See-through|The wallpaper is clearly visible." "35|Very see-through|Mostly wallpaper — harder to read."; do
    IFS='|' read -r n l d <<<"$o"
    ui_item "$l" "$n" "$d" "$n%" "$DIM"
  done
  UI_HINT="↑↓ move · enter choose · esc back"; UI_START=""
  ui_run
  [ "$UI_RET" = enter ] || return 1
  WP_ANS="${UI_VAL[$UI_PICK]}"
}

# ── pickers (arrow keys) ───────────────────────────────────────────
UI_PICKER=""
# shell_pick_style / _theme / _starship / _extras — each returns 1 on Esc
shell_pick_style() {
  local s i=0 start=0
  prompt_warm style "${PROMPT_STYLES[@]}"
  ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=style; UI_TITLE="1/5  Prompt style"
  _RF_PV_THEME="$PROMPT_THEME"
  for s in "${PROMPT_STYLES[@]}"; do
    [ "$s" = "$PROMPT_STYLE" ] && start=$i
    ui_item "${PROMPT_STYLE_LABEL[$s]}" "$s" "${PROMPT_STYLE_DESC[$s]}" "$([ "$s" = "$PROMPT_STYLE" ] && echo "current")" "$GREEN"
    i=$((i + 1))
  done
  UI_HINT="↑↓ preview · enter choose · esc cancel"; UI_START="$start"
  ui_run; UI_PICKER=""
  [ "$UI_RET" = enter ] || return 1
  PROMPT_STYLE="${UI_VAL[$UI_PICK]}"
}
shell_pick_theme() {
  local t i=0 start=0
  prompt_warm theme "${PROMPT_THEMES[@]}"
  ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=theme; UI_TITLE="2/5  Color theme for '${PROMPT_STYLE}'"
  _RF_PV_STYLE="$PROMPT_STYLE"
  for t in "${PROMPT_THEMES[@]}"; do
    [ "$t" = "$PROMPT_THEME" ] && start=$i
    ui_item "$t" "$t" "${PROMPT_THEME_DESC[$t]}" "$([ "$t" = "$PROMPT_THEME" ] && echo "current")" "$GREEN"
    i=$((i + 1))
  done
  ui_item "$(shell_edit_label)" __edit "Change any of the ten colors and watch the prompt change. Starts from the theme you're using now." "" ""
  UI_HINT="↑↓ preview · enter choose · esc back"; UI_START="$start"
  ui_run; UI_PICKER=""
  [ "$UI_RET" = enter ] || return 1
  if [ "${UI_VAL[$UI_PICK]}" = __edit ]; then shell_edit_theme && return 0; shell_pick_theme; return; fi
  PROMPT_THEME="${UI_VAL[$UI_PICK]}"
}
shell_edit_label() { [ -n "$CUSTOM_BASE" ] && echo "Edit your own colors…" || echo "Make your own colors…"; }
# ←→ on the editor: the next color of the palette, or the next theme to start from
shell_edit_step() {
  local dir="$1" i n cur list=() v="${UI_VAL[$UI_CUR]}" c e
  case "$v" in
    base)
      for e in "${PROMPT_THEMES[@]}"; do [ "$e" = custom ] || list+=("$e"); done; cur="$CUSTOM_BASE" ;;
    use) return 0 ;;
    *) read -ra c <<<"${PROMPT_THEME_COLORS[custom]}"; cur="${c[$v]}"
       for e in "${COLOR_PALETTE[@]}"; do list+=("${e%%:*}"); done ;;
  esac
  n=${#list[@]}; [ "$dir" -gt 0 ] && i=-1 || i=0   # a color that isn't in the palette starts at its ends
  for e in "${!list[@]}"; do [ "${list[$e]}" = "$cur" ] && { i=$e; break; }; done
  cur="${list[$(( (i + dir + n) % n ))]}"
  # shellcheck disable=SC2046   # ten numbers
  if [ "$v" = base ]; then custom_theme_set "$cur" $(theme_numbers "$cur"); else custom_theme_slot "$v" "$cur"; fi
  shell_edit_rows
}
shell_edit_rows() {  # the right-hand column of the editor
  local c i; read -ra c <<<"${PROMPT_THEME_COLORS[custom]}"
  UI_RP[0]="‹ ${CUSTOM_BASE} ›"; UI_RC[0]="$CYAN"
  for i in "${!COLOR_SLOTS[@]}"; do UI_RP[i+1]="███ $(color_name "${c[$i]}")"; UI_RC[i+1]=$'\e[38;5;'"${c[$i]}m"; done
}
shell_edit_theme() {  # 0 = PROMPT_THEME is now "custom"; 1 = everything as before
  local i s start=1 v kb="$CUSTOM_BASE" kc="${PROMPT_THEME_COLORS[custom]:-}"
  # shellcheck disable=SC2046   # ten numbers
  [ -n "$CUSTOM_BASE" ] || custom_theme_set "$PROMPT_THEME" $(theme_numbers "$PROMPT_THEME")
  while :; do
    ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=""; UI_TITLE="2/5  Your own colors"; UI_LRFN=shell_edit_step
    _RF_PV_STYLE="$PROMPT_STYLE"; _RF_PV_THEME=custom; [ "$PROMPT_STYLE" != starship ] || STARSHIP_PRESET=redforge
    ui_item "Start over from" base "←→ loads another theme's ten colors. Your changes below are replaced." "" ""
    for i in "${!COLOR_SLOTS[@]}"; do s="${COLOR_SLOTS[$i]}"; ui_item "${COLOR_SLOT_LABEL[$s]}" "$i" "${COLOR_SLOT_DESC[$s]}" "" ""; done
    ui_item "Use these colors" use "Saved as the theme 'custom' when you apply the setup at the end." "" ""
    shell_edit_rows
    UI_HINT="↑↓ move · ←→ change · enter all colors, or type one · esc back"; UI_START="$start"
    ui_run
    if [ "$UI_RET" != enter ]; then
      if [ -n "$kb" ]; then # shellcheck disable=SC2086   # ten numbers
        custom_theme_set "$kb" $kc
      else CUSTOM_BASE=""; unset 'PROMPT_THEME_COLORS[custom]'; PROMPT_THEMES=("${PROMPT_THEMES[@]/#custom/}")
        for i in "${!PROMPT_THEMES[@]}"; do [ -n "${PROMPT_THEMES[$i]}" ] || unset "PROMPT_THEMES[$i]"; done; fi
      return 1
    fi
    start="$UI_PICK"; v="${UI_VAL[$UI_PICK]}"
    case "$v" in
      use) PROMPT_THEME=custom; return 0 ;;
      base) ;;
      *) shell_edit_color "$v" ;;
    esac
  done
}
shell_edit_color() {  # <slot index> — every palette color with the preview, or type a value
  local e c a n i=0 start=0 s="${COLOR_SLOTS[$1]}"
  _RF_SLOT="$1"; read -ra c <<<"${PROMPT_THEME_COLORS[custom]}"
  ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=color; UI_TITLE="Color for: ${COLOR_SLOT_LABEL[$s]}"
  for e in "${COLOR_PALETTE[@]}"; do
    [ "${e%%:*}" = "${c[$1]}" ] && start=$i
    ui_item "${e#*:}" "${e%%:*}" "${COLOR_SLOT_DESC[$s]}" "██████ ${e%%:*}" $'\e[38;5;'"${e%%:*}m"; i=$((i + 1))
  done
  ui_item "Type a value…" "" "A number from 0 to 255, or a web color like #ff8800 (the nearest of the 256 terminal colors is used)." "" ""
  UI_HINT="↑↓ preview · enter choose · esc back"; UI_START="$start"
  ui_run; UI_PICKER=""
  [ "$UI_RET" = enter ] || return 0
  n="${UI_VAL[$UI_PICK]}"
  if [ -z "$n" ]; then
    clear 2>/dev/null || true
    read -rp "$(echo -e "${CYAN}?${NC} ${COLOR_SLOT_LABEL[$s]} — 0-255 or #rrggbb: ")" a
    n="$(color_num "$a")" || { [ -z "$a" ] || { warn "'$a' isn't a color."; pauseenter; }; return 0; }
  fi
  custom_theme_slot "$1" "$n"
}
shell_pick_starship() {
  local p t i=0 start=0 keep="$STARSHIP_PRESET" vals=()
  for t in "${PROMPT_THEMES[@]}"; do vals+=("redforge:$t"); done
  for p in "${STARSHIP_PRESETS[@]}"; do [ "$p" = redforge ] || vals+=("$p:$PROMPT_THEME"); done
  prompt_warm starship "${vals[@]}"; STARSHIP_PRESET="$keep"
  ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=starship; UI_TITLE="2/5  Starship look"
  _RF_PV_STYLE=starship
  ui_head "RedForge color themes"
  for t in "${PROMPT_THEMES[@]}"; do
    [ "$STARSHIP_PRESET" = redforge ] && [ "$t" = "$PROMPT_THEME" ] && start=$i
    ui_item "$t" "redforge:$t" "${PROMPT_THEME_DESC[$t]} Starship config generated by RedForge; arrows need fonts-powerline." "" ""
    i=$((i + 1))
  done
  ui_item "$(shell_edit_label)" redforge:__edit "Change any of the ten colors and watch the prompt change." "" ""; i=$((i + 1))
  ui_head "Starship's own presets"
  for p in "${STARSHIP_PRESETS[@]}"; do
    [ "$p" = redforge ] && continue
    [ "$p" = "$STARSHIP_PRESET" ] && start=$((i + 1))
    ui_item "$p" "$p:$PROMPT_THEME" "Starship's built-in '$p' preset. Icons need a Nerd Font (fonts-nerd-symbols); plain-text-symbols and no-nerd-font work with any font." "" ""
    i=$((i + 1))
  done
  [ "$STARSHIP_PRESET" = redforge ] && start=$((start + 1))   # skip the first heading row
  UI_HINT="↑↓ preview · enter choose · esc back"; UI_START="$start"
  ui_run; UI_PICKER=""
  [ "$UI_RET" = enter ] || return 1
  if [ "${UI_VAL[$UI_PICK]}" = redforge:__edit ]; then shell_edit_theme && return 0; STARSHIP_PRESET="$keep"; shell_pick_starship; return; fi
  STARSHIP_PRESET="${UI_VAL[$UI_PICK]%%:*}"
  [ "$STARSHIP_PRESET" = redforge ] && PROMPT_THEME="${UI_VAL[$UI_PICK]#*:}"
  return 0
}
shell_show_from_ticks() {   # the ticked parts → PROMPT_SHOW ("" when they're just the style's default)
  local i got=""
  for ((i = 0; i < UI_N; i++)); do [ "${UI_SEL[$i]}" = 1 ] && got+="${UI_VAL[$i]} "; done
  PROMPT_SHOW="$(prompt_show_norm "${got% }")"
}
prompt_show_norm() {   # <parts> → fixed order, "none", or "" for the style's default
  local e out="" def=""
  for e in "${PROMPT_PARTS[@]}"; do
    [[ " $1 " == *" $e "* ]] && out+="$e "
    [[ " ${PROMPT_SHOW_DEFAULT[$PROMPT_STYLE]} " == *" $e "* ]] && def+="$e "
  done
  if [ "$out" = "$def" ]; then return 0; fi
  out="${out% }"; echo "${out:-none}"
}
shell_pick_show() {
  local p on keep="$PROMPT_SHOW"
  ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=show; UI_TITLE="3/5  What the prompt shows"
  _RF_PV_STYLE="$PROMPT_STYLE"; _RF_PV_THEME="$PROMPT_THEME"
  for p in "${PROMPT_PARTS[@]}"; do
    prompt_shows "$p" && on=1 || on=0
    ui_item "${PROMPT_PART_LABEL[$p]}" "$p" "${PROMPT_PART_DESC[$p]}" "$([[ " ${PROMPT_SHOW_DEFAULT[$PROMPT_STYLE]} " == *" $p "* ]] && echo "default")" "$DIM" "$on"
  done
  UI_MODE=multi; UI_HINT="↑↓ move · space tick · enter next · esc back"
  ui_run; UI_PICKER=""
  [ "$UI_RET" = enter ] || { PROMPT_SHOW="$keep"; return 1; }
  shell_show_from_ticks
}
shell_pick_extras() {
  local e
  ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=extras; UI_TITLE="4/5  Extras"
  _RF_PV_STYLE="$PROMPT_STYLE"; _RF_PV_THEME="$PROMPT_THEME"
  for e in "${SHELL_EXTRAS[@]}"; do
    ui_item "${SHELL_EXTRA_LABEL[$e]}" "$e" "${SHELL_EXTRA_DESC[$e]}" "" "" "$([[ " $SHELL_EXTRAS_ON " == *" $e "* ]] && echo 1 || echo 0)"
  done
  UI_MODE=multi; UI_HINT="↑↓ move · space tick · enter next · esc back"
  ui_run; UI_PICKER=""
  [ "$UI_RET" = enter ] || return 1
  local on="" i
  for ((i = 0; i < UI_N; i++)); do [ "${UI_SEL[$i]}" = 1 ] && on+="${UI_VAL[$i]} "; done
  SHELL_EXTRAS_ON="${on% }"
}

# Walk the five screens; Esc on a screen goes back one step. Returns 1 if cancelled.
shell_picker() {
  local stage=1 back
  while :; do
    # Starship's own presets decide themselves what they show
    if [ "$PROMPT_STYLE" = starship ] && [ "$STARSHIP_PRESET" != redforge ]; then back=2; else back=3; fi
    case "$stage" in
      1) shell_pick_style || return 1; stage=2
         if [ "$PROMPT_STYLE" = powerline ] && ! rf_has_glyph_font; then
           ui_leave; clear 2>/dev/null || true
           shell_preview_deps powerline || true; _RF_PREVIEW=()
         fi ;;
      2) if [ "$PROMPT_STYLE" = starship ]; then
           if ! command -v starship >/dev/null 2>&1 || ! rf_has_glyph_font || ! rf_has_nerd_font; then
             ui_leave; clear 2>/dev/null || true
             if ! shell_preview_deps starship && ! command -v starship >/dev/null 2>&1; then
               warn "Starship isn't installed — pick another style."; pauseenter; stage=1; continue
             fi
             _RF_PREVIEW=()
           fi
           if ! shell_pick_starship; then stage=1; elif [ "$STARSHIP_PRESET" = redforge ]; then stage=3; else stage=4; fi
         else
           shell_pick_theme && stage=3 || stage=1
         fi ;;
      3) shell_pick_show && stage=4 || stage=2 ;;
      4) shell_pick_extras && stage=5 || stage=$back ;;
      5) shell_pick_also && return 0 || stage=4 ;;
    esac
  done
}

# ./redforge shell styles — every style in the current theme, plus every theme, rendered
cmd_shell_styles() {
  local s t p
  shell_conf_load
  if [ -z "${RF_STYLES_NODEPS:-}" ] && { ! command -v starship >/dev/null 2>&1 || ! rf_has_glyph_font || ! rf_has_nerd_font; }; then
    shell_preview_deps starship || true
    _RF_PREVIEW=()
  fi
  rf_has_glyph_font || note "No font with the Powerline arrows found — they may show as boxes (sudo apt install fonts-powerline)."
  rf_has_nerd_font  || note "No Nerd Font icons found — Starship's own presets show boxes (sudo apt install fonts-nerd-symbols)."
  section "Prompt styles  (theme: $PROMPT_THEME)"
  for s in "${PROMPT_STYLES[@]}"; do
    [ "$s" = starship ] && continue
    echo -e "\n  ${BOLD}${s}${NC}  ${DIM}${PROMPT_STYLE_LABEL[$s]#* — }${NC}"
    prompt_render "$s" "$PROMPT_THEME" idle | sed 's/^/    /'; echo
    prompt_render "$s" "$PROMPT_THEME" busy | sed 's/^/    /'; echo
  done
  section "When the VPN drops, and compact history  (style: $PROMPT_STYLE)"
  echo -e "\n  ${BOLD}VPN drop${NC}  ${DIM}for every style that shows the VPN IP${NC}"
  s="$PROMPT_STYLE"; [ "$s" != starship ] || [ "$STARSHIP_PRESET" = redforge ] || s=hud   # Starship's own presets have no VPN
  preview_vpn_down "$s" "$PROMPT_THEME" | sed 's/^/    /'; echo
  echo -e "\n  ${BOLD}compact${NC}  ${DIM}(extra) old prompts on one line, the current one in full${NC}"
  { preview_compact "$PROMPT_STYLE" "$PROMPT_THEME"; prompt_render "$PROMPT_STYLE" "$PROMPT_THEME" idle; } | sed 's/^/    /'; echo
  section "Color themes  (classic, powerline, and the extra toolcolors)"
  for t in "${PROMPT_THEMES[@]}"; do
    echo -e "\n  ${BOLD}${t}${NC}  ${DIM}${PROMPT_THEME_DESC[$t]}${NC}"
    prompt_render classic "$t" busy | sed 's/^/    /'; echo
    prompt_render powerline "$t" busy | sed 's/^/    /'; echo
    preview_toolcolors "$t" | sed 's/^/    /'
  done
  section "Starship"
  if ! command -v starship >/dev/null 2>&1; then
    echo -e "\n  ${DIM}Starship isn't installed, so it can't be drawn. Install it with: sudo apt install starship — then run this again.${NC}"
  else
    local keep="$STARSHIP_PRESET"
    STARSHIP_PRESET=redforge
    for t in "${PROMPT_THEMES[@]}"; do
      echo -e "\n  ${BOLD}starship · ${t}${NC}  ${DIM}(RedForge theme)${NC}"
      prompt_render starship "$t" busy | sed 's/^/    /'; echo
    done
    for p in "${STARSHIP_PRESETS[@]}"; do
      [ "$p" = redforge ] && continue
      STARSHIP_PRESET="$p"
      echo -e "\n  ${BOLD}starship · ${p}${NC}  ${DIM}(Starship preset)${NC}"
      prompt_render starship "$PROMPT_THEME" busy | sed 's/^/    /'; echo
    done
    STARSHIP_PRESET="$keep"
  fi
  echo ""
  info "Nothing was changed. Apply one with ./${APP_CMD} shell (or --dry-run shell to click through the picker)."
}

# Copy ~/.zshrc to ~/.zshrc.bak.<time>. Keeps the 5 newest plus the very first one (your original).
shell_backup_zshrc() {
  local f="$1" b all=() old i
  b="$f.bak.$(date +%s%N)"
  cp "$f" "$b" || { error "Couldn't back up $f — nothing changed."; return 1; }
  info "Backup: ${b/#$HOME/\~}"
  mapfile -t all < <(find "$(dirname "$f")" -maxdepth 1 -type f -name "$(basename "$f").bak.*" -printf '%f\n' 2>/dev/null \
    | grep -E '\.bak\.[0-9]{10,19}$' | awk -F. '{ print substr($NF, 1, 10), $0 }' | sort | cut -d' ' -f2-)
  old=$(( ${#all[@]} - 6 ))
  [ "$old" -gt 0 ] || return 0
  for ((i = 1; i <= old; i++)); do rm -f -- "$(dirname "$f")/${all[$i]}"; done
  note "Removed $old old backup(s): the 5 newest and your original are kept."
}

RF_FZF_LINE='[ -n "$(command -v fzf)" ] && eval "$(fzf --zsh)"'
shell_wire_plugins() {
  local zshrc="$1"
  # Plugin sourcing — apt packages install to /usr/share
  local autosuggest_path="/usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
  local highlight_path="/usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"

  if [ -f "$autosuggest_path" ] && ! grep -q "zsh-autosuggestions.zsh" "$zshrc"; then
    echo "source ${autosuggest_path}" >> "$zshrc"
    info "Wired in zsh-autosuggestions (ghost-text suggestions as you type)"
  fi

  if [ -f "$highlight_path" ] && ! grep -q "zsh-syntax-highlighting.zsh" "$zshrc"; then
    echo "source ${highlight_path}" >> "$zshrc"
    info "Wired in zsh-syntax-highlighting (commands color as valid/invalid while typing)"
  fi

  # fzf: Ctrl+R fuzzy history search, Ctrl+T fuzzy file finder
  if command -v fzf &>/dev/null; then
    if fzf --zsh > /dev/null 2>&1; then
      if ! grep -q "fzf --zsh" "$zshrc"; then
        echo '[ -n "$(command -v fzf)" ] && eval "$(fzf --zsh)"' >> "$zshrc"
        info "Wired in fzf (Ctrl+R fuzzy history, Ctrl+T fuzzy file search)"
      fi
    else
      local fzf_bindings="/usr/share/doc/fzf/examples/key-bindings.zsh"
      local fzf_completion="/usr/share/doc/fzf/examples/completion.zsh"
      if [ -f "$fzf_bindings" ] && ! grep -q "fzf/examples/key-bindings.zsh" "$zshrc"; then
        echo "source ${fzf_bindings}" >> "$zshrc"
      fi
      if [ -f "$fzf_completion" ] && ! grep -q "fzf/examples/completion.zsh" "$zshrc"; then
        echo "source ${fzf_completion}" >> "$zshrc"
      fi
      info "Wired in fzf (older package layout, using shipped example scripts)"
    fi
  fi
}

# ── root's own zsh ──
# sudo -s / sudo -i read /root/.zshrc, so the look is written there too: same style and extras, red
# user and frame. RedForge runs itself as root for this, with the choices as arguments.
_root_home() { getent passwd root | cut -d: -f6; }
_shell_as_root() {  # style|remove …
  # REDFORGE_REEXEC: without it 99-main.sh sees sudo and re-launches as the user again
  sudo env -u XDG_CONFIG_HOME -u ZDOTDIR REDFORGE_REEXEC=1 HOME="$(_root_home)" bash "$RF_SELF" shell __root "$@"
}
shell_style_root() {
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would style root's zsh too ($(_root_home)/.zshrc, backup first): same style, red user"; return 0; fi
  ensure_sudo
  # atuin keeps a database per user; root gets the rest
  local ex; ex="$(sed -E 's/\batuin\b//; s/ +/ /g; s/^ | $//g' <<<"$SHELL_EXTRAS_ON")"
  run_step "Styling root's shell (red user, so you can tell)" _shell_as_root style "$PROMPT_STYLE" "$PROMPT_THEME" "$STARSHIP_PRESET" "$ex" "$(shell_also_on bash && echo bash)" "$PROMPT_SHOW" "${CUSTOM_BASE:+$CUSTOM_BASE ${PROMPT_THEME_COLORS[custom]}}" || return 1
  case "$(getent passwd root | cut -d: -f7)" in */zsh) ;; *) note "Root's login shell isn't zsh: 'sudo -s' shows the new look, 'sudo -i' doesn't." ;; esac
}
cmd_shell_root() {  # runs as root: style <style> <theme> <preset> <extras> <bash|""> <show> <custom theme|""> | remove
  [ "$(id -u)" -eq 0 ] || { error "Internal command — use: ./${APP_CMD} shell --root"; return 1; }
  local f="$HOME/.zshrc" x
  if [ "${1:-}" = remove ]; then shell_also_remove bash; shell_remove_from "$f"; return; fi
  # shellcheck disable=SC2086   # base + ten numbers
  [ $# -ne 8 ] || [ -z "$8" ] || custom_theme_set $8 || { error "Bad arguments."; return 1; }
  [ "${1:-}" = style ] && [ $# -eq 8 ] && [[ " ${PROMPT_STYLES[*]} " == *" $2 "* ]] && [ -n "${PROMPT_THEME_COLORS[$3]:-}" ] \
    && [[ " ${STARSHIP_PRESETS[*]} " == *" $4 "* ]] || { error "Bad arguments."; return 1; }
  PROMPT_STYLE="$2"; PROMPT_THEME="$3"; STARSHIP_PRESET="$4"; SHELL_EXTRAS_ON=""; SHELL_ROOT=no; RF_ROOT_VARIANT=true
  PROMPT_SHOW=""; [ -z "$7" ] || PROMPT_SHOW="$(prompt_show_norm "$7")"
  SHELL_ALSO=""; [ "$6" = bash ] && SHELL_ALSO=bash
  SHELL_ALSO_SET=true
  for x in $5; do [ -n "${SHELL_EXTRA_LABEL[$x]:-}" ] && SHELL_EXTRAS_ON+="${SHELL_EXTRAS_ON:+ }$x"; done
  [ -f "$f" ] || { [ -f /etc/skel/.zshrc ] && cp /etc/skel/.zshrc "$f" || touch "$f"; }
  shell_backup_zshrc "$f" && shell_wire_plugins "$f" && shell_apply_prompt && shell_also_apply
}

# ── remove ──
shell_remove_from() {  # zshrc — take out RedForge's blocks and the plugin lines it added, nothing else
  local f="$1" tmp st="$HOME/.config/starship.toml"
  if [ -f "$f" ]; then
    shell_backup_zshrc "$f" || return 1
    shell_strip_legacy "$f"
    tmp="$(mktemp)" || return 1
    # only lines exactly as shell_wire_plugins writes them; Kali's own versions look different
    grep -vxF -e 'source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh' \
      -e 'source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh' -e "$RF_FZF_LINE" \
      -e 'source /usr/share/doc/fzf/examples/key-bindings.zsh' -e 'source /usr/share/doc/fzf/examples/completion.zsh' "$f" > "$tmp"
    [ $? -le 1 ] && { cmp -s "$tmp" "$f" || cat "$tmp" > "$f"; }
    rm -f "$tmp"
    info "RedForge's prompt, history settings and extras are out of ${f/#$HOME/\~}. Your own lines are untouched."
  fi
  if [ -f "$st" ] && head -1 "$st" | grep -q "^# RedForge theme"; then rm -f "$st"; info "Removed the Starship config RedForge generated."
  elif [ "$PROMPT_STYLE" = starship ] && [ -f "$st" ]; then note "Left ~/.config/starship.toml in place (a Starship preset, maybe edited by you)."; fi
  shell_bat_apply remove
  rm -f "$SHELL_CONF" "$(shell_engage_file)"
}
cmd_shell_remove() {
  local a
  banner; shell_conf_load
  section "Remove the RedForge shell setup"
  local t also="" mine=false
  grep -qE '^# (pimpmypentest|pentestkit|redforge)-(exegol-prompt|prompt|history-tuning|extras)-start' "$HOME/.zshrc" 2>/dev/null && mine=true
  for t in "${SHELL_ALSO_ALL[@]}"; do shell_also_has "$t" && also+="${also:+, }${SHELL_ALSO_LABEL[$t]%% —*}"; done
  if [ "$mine" = false ] && [ -z "$also" ]; then info "There's no RedForge shell setup in ~/.zshrc."; return 0; fi
  echo -e "  Takes out the prompt, history settings, extras$([ "$SHELL_ROOT" = yes ] && echo ", and the same in root's shell")$([ -n "$also" ] && echo ", and the look in: $also"). Everything else in those files stays."
  if [ "$DRY_RUN" = true ]; then echo -e "${DIM}[dry-run]${NC} would back up ~/.zshrc and remove RedForge's blocks from it"; return 0; fi
  if [ "$ASSUME_YES" != true ]; then
    [ -t 0 ] || { warn "Not a terminal — re-run with --yes."; return 1; }
    read -rp "$(echo -e "${CYAN}?${NC} Remove it? (a backup is taken first) [y/N]: ")" a
    [[ "$a" =~ ^[Yy]$ ]] || { note "Nothing changed."; return 0; }
  fi
  if [ "$SHELL_ROOT" = yes ]; then ensure_sudo; run_step "Removing it from root's shell" _shell_as_root remove || warn "Root's shell wasn't changed."; fi
  for t in "${SHELL_ALSO_ALL[@]}"; do shell_also_remove "$t"; done
  shell_remove_from "$HOME/.zshrc" || return 1
  grep -qxF "$RF_BLOCK_BEGIN" "$HOME/.zshrc" 2>/dev/null && note "Kept: the PATH block your pipx, Go, Rust and Nim tools need."
  note "Terminal background: ./${APP_CMD} terminal kali puts Kali's back. Zsh stays your shell."
  note "Open a new terminal to see it."
}

cmd_shell() {
  banner
  shell_conf_load
  # flags: --style <s> --theme <t> --preset <starship-preset> --extras <a,b|none>  (no picker)
  local flags=false a ans="" got_theme=false got_preset=false got_show=unset got_colors=""
  while [ $# -gt 0 ]; do
    a="$1"; shift
    case "$a" in
      --style)  [[ " ${PROMPT_STYLES[*]} " == *" ${1:-} "* ]] || { error "Unknown style '${1:-}'. Styles: ${PROMPT_STYLES[*]}"; return 1; }; PROMPT_STYLE="$1"; shift; flags=true ;;
      --colors) [ -n "${1:-}" ] || { error "--colors needs a list like frame=33,user=#ff8800. Parts: ${COLOR_SLOTS[*]}"; return 1; }; got_colors="$1"; shift; flags=true ;;
      --theme)  [ "${1:-}" != custom ] || [ -n "$CUSTOM_BASE" ] || { error "You don't have your own theme yet. Make one with: ./${APP_CMD} shell --colors frame=33,accent=#ff8800   (or in the picker)"; return 1; }
                [ -n "${PROMPT_THEME_COLORS[${1:-x}]:-}" ] || { error "Unknown theme '${1:-}'. Themes: ${PROMPT_THEMES[*]}"; return 1; }; PROMPT_THEME="$1"; shift; flags=true; got_theme=true ;;
      --preset) got_preset=true; [[ " ${STARSHIP_PRESETS[*]} " == *" ${1:-} "* ]] || { error "Unknown Starship preset '${1:-}'. Presets: ${STARSHIP_PRESETS[*]}"; return 1; }; STARSHIP_PRESET="$1"; shift; flags=true ;;
      --show)   local w ws=""; [ -n "${1:-}" ] || { error "--show needs a list: ${PROMPT_PARTS[*]} (or none, default)"; return 1; }
                for w in ${1//,/ }; do case "$w" in none|default) continue ;; esac; [ -n "${PROMPT_PART_LABEL[$w]:-}" ] || { error "Unknown part '$w' for --show. Parts: ${PROMPT_PARTS[*]} (or none, default)"; return 1; }; ws+="$w "; done
                got_show="${ws% }"; [ "$1" != default ] || got_show=default; shift; flags=true ;;
      --extras) local x ok=""; for x in ${1//,/ }; do [ "$x" = none ] && continue; [ -n "${SHELL_EXTRA_LABEL[$x]:-}" ] || { error "Unknown extra '$x'. Extras: ${SHELL_EXTRAS[*]}"; return 1; }; ok+="$x "; done
                SHELL_EXTRAS_ON="${ok% }"; shift; flags=true ;;
      --also)    local y got=""; for y in ${1//,/ }; do [ "$y" = none ] && continue; [ "$y" = powershell ] && y=pwsh; [ -n "${SHELL_ALSO_LABEL[$y]:-}" ] || { error "Unknown name '$y' for --also. Use: ${SHELL_ALSO_ALL[*]} (or none)"; return 1; }; got+="$y "; done
                 [ -n "${1:-}" ] || { error "--also needs a list: bash,tmux,pwsh or none"; return 1; }
                 SHELL_ALSO="${got% }"; SHELL_ALSO_SET=true; shift; flags=true ;;
      --root)    SHELL_ROOT=yes; flags=true ;;
      --no-root) SHELL_ROOT=no; flags=true ;;
      *) error "Unknown option: $a"; echo "Usage: ./${APP_CMD} shell [--style ${PROMPT_STYLES[*]// /|}] [--theme <theme>] [--colors frame=33,user=#ff8800,…] [--preset <starship-preset>] [--show client,target,vpn,git,venv,took,exit,clock|none|default] [--extras helpers,zoxide,eza,atuin,engage,safehist,compact,toolcolors|none] [--also bash,tmux,pwsh|none] [--root|--no-root]"; return 1 ;;
    esac
  done

  if [ -n "$got_colors" ]; then   # changes on top of the theme in use (or --theme)
    # shellcheck disable=SC2046   # ten numbers
    [ "$PROMPT_THEME" = custom ] || custom_theme_set "$PROMPT_THEME" $(theme_numbers "$PROMPT_THEME")
    local pair k n idx
    for pair in ${got_colors//,/ }; do
      k="${pair%%=*}"; idx=""; for n in "${!COLOR_SLOTS[@]}"; do [ "${COLOR_SLOTS[$n]}" = "$k" ] && idx="$n"; done
      [ -n "$idx" ] && [[ "$pair" == *=* ]] || { error "Unknown part '$k' for --colors. Parts: ${COLOR_SLOTS[*]}"; return 1; }
      n="$(color_num "${pair#*=}")" || { error "'${pair#*=}' isn't a color. Use 0-255, #rrggbb, or a name like orange."; return 1; }
      custom_theme_slot "$idx" "$n"
    done
    PROMPT_THEME=custom; got_theme=true
  fi

  # --theme alone with Starship means "Starship in this RedForge theme"
  [ "$got_theme" = true ] && [ "$got_preset" = false ] && STARSHIP_PRESET=redforge
  case "$got_show" in unset) ;; default) PROMPT_SHOW="" ;; *) PROMPT_SHOW="$(prompt_show_norm "$got_show")" ;; esac
  [ "$got_show" = unset ] || [ "$PROMPT_STYLE" != starship ] || [ "$STARSHIP_PRESET" = redforge ] || note "--show has no effect on Starship's own presets; use a RedForge theme for that."
  local zshrc="$HOME/.zshrc"
  if [ "$flags" = false ] && ui_interactive; then
    shell_picker || { clear 2>/dev/null || true; warn "Cancelled — no changes made."; return 0; }
    clear 2>/dev/null || true
    banner
  fi

  section "Your shell"
  echo -e "  ${BOLD}Prompt${NC}  ${PROMPT_STYLE_LABEL[$PROMPT_STYLE]%% —*}$([ "$PROMPT_STYLE" = starship ] && echo " · $(starship_label)" || echo " · theme ${PROMPT_THEME}")"
  if [ "$PROMPT_STYLE" != starship ] || [ "$STARSHIP_PRESET" = redforge ]; then local shown; shown="$(prompt_shown)"; echo -e "  ${BOLD}Shows${NC}   ${shown:-nothing extra}"; fi
  echo -e "  ${BOLD}Extras${NC}  ${SHELL_EXTRAS_ON:-none}"
  if prompt_shows client && ! shell_engage_on && [ -n "$PROMPT_SHOW" ]; then note "The client only shows with the Engagements extra (--extras …,engage)."; fi
  [ -z "$SHELL_ALSO" ] || echo -e "  ${BOLD}Also${NC}    ${SHELL_ALSO// /, }"
  echo -e "  ${BOLD}Always${NC}  zsh-autosuggestions, zsh-syntax-highlighting, fzf (Ctrl+R / Ctrl+T), 50k shared history"
  echo ""
  prompt_render "$PROMPT_STYLE" "$PROMPT_THEME" idle | sed 's/^/    /'; echo
  prompt_render "$PROMPT_STYLE" "$PROMPT_THEME" busy | sed 's/^/    /'; echo
  echo ""
  shell_has_legacy "$zshrc" && note "Your ~/.zshrc has prompt/history blocks from an older version of this script — they get replaced, not duplicated."

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would install zsh, fzf, zsh-autosuggestions, zsh-syntax-highlighting$([ -n "$SHELL_EXTRAS_ON" ] && echo " + packages for: $SHELL_EXTRAS_ON"), back up ~/.zshrc and write the blocks above."
    shell_apply_prompt
    shell_also_apply
    shell_terminal_scheme
    [ "$SHELL_ROOT" = yes ] && [ "$(id -u)" -ne 0 ] && shell_style_root
    return 0
  fi
  if [ "$flags" = false ] && [ "$ASSUME_YES" != true ] && [ -t 0 ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Apply this to ~/.zshrc? (a backup is taken first) [Y/n]: ")" a
    [[ "$a" =~ ^[Nn]$ ]] && { warn "Skipped — no changes made."; return 0; }
  fi

  preflight_shell
  shell_need_packages

  local current_shell
  current_shell="$(getent passwd "$(whoami)" | cut -d: -f7)"

  if [ ! -f "$zshrc" ]; then
    warn "No ~/.zshrc found yet — creating one."
    touch "$zshrc"
  fi

  shell_backup_zshrc "$zshrc" || return 1
  shell_wire_plugins "$zshrc"

  shell_apply_prompt || return 1
  shell_also_apply
  shell_terminal_scheme

  if [ "$(id -u)" -ne 0 ]; then
    if [ "$flags" = false ] && [ "$ASSUME_YES" != true ] && [ -t 0 ]; then
      a=y; [ "$SHELL_ROOT" = no ] && a=n
      read -rp "$(echo -e "${CYAN}?${NC} Give root's shell (sudo -s) the same look, with a red user so you can tell? [$([ "$a" = y ] && echo Y/n || echo y/N)]: ")" ans
      case "${ans:-$a}" in [Yy]*) SHELL_ROOT=yes ;; *) SHELL_ROOT=no ;; esac
      shell_conf_save
    fi
    if [ "$SHELL_ROOT" = yes ]; then shell_style_root || warn "Root's shell wasn't changed; yours is done."; fi
  fi

  echo ""
  if [ "$current_shell" != "$(command -v zsh)" ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Current login shell is '${current_shell}'. Set zsh as default? [Y/n]: ")" setshell
    if [[ ! "$setshell" =~ ^[Nn]$ ]]; then
      # Run directly in the foreground instead of through run_step —
      # run_step backgrounds the command and redraws a spinner over the
      # same terminal line every 100ms, which stomps on sudo's password
      # prompt while you're trying to type it (looks like repeated
      # "Sorry, try again" even with a correct password).
      step "Setting zsh as default shell — sudo may prompt for your password:"
      if sudo chsh -s "$(command -v zsh)" "$(whoami)"; then
        info "Default shell set to zsh."
      else
        warn "Could not set zsh as default shell. Run this yourself later: sudo chsh -s $(command -v zsh) $(whoami)"
      fi
    fi
  else
    info "zsh is already your default shell."
  fi

  echo ""
  info "Shell setup complete. Run 'zsh' now or log out/in to see it in action."
  info "Type a command you've run before to see it ghosted in gray; -> or End to accept."
  info "Ctrl+R fuzzy-searches history; new commands only ghost after they've been run once."
  info "Re-run './${APP_CMD} shell' any time to switch style/theme — managed blocks always refresh cleanly."
  info "See every style and theme side by side: './${APP_CMD} shell styles'"
  info "If anything breaks, './${APP_CMD} shell restore' rolls ~/.zshrc back to a pre-change backup, and 'shell remove' takes out only RedForge's part."
}

# ── Restore ──────────────────────────────────────────────────────
# Undo path for cmd_shell. Every run of cmd_shell backs up ~/.zshrc to
# ~/.zshrc.bak.<unix-timestamp> before touching it; this lists those
# snapshots (newest first) and restores the chosen one. The ~/.zshrc
# being replaced is itself snapshotted first, so a restore is never a
# one-way trip either.
cmd_shell_restore() {
  banner

  local zshrc="$HOME/.zshrc"
  local backups=()
  while IFS= read -r -d '' f; do
    backups+=("$f")
  done < <(find "$HOME" -maxdepth 1 -name ".zshrc.bak.*" -print0 2>/dev/null | sort -zr)

  if [ ${#backups[@]} -eq 0 ]; then
    warn "No ~/.zshrc backups found (looked for ~/.zshrc.bak.*)."
    warn "A backup is only created the first time './${APP_CMD} shell' runs."
    return 1
  fi

  echo -e "${CYAN}Available backups (newest first):${NC}\n"
  local i=1 f ts human
  for f in "${backups[@]}"; do
    ts="${f##*.bak.}"
    # Backups may carry a plain-seconds timestamp (older versions) or
    # seconds+nanoseconds (current) — always take the first 10 digits
    # so date -d gets a seconds-since-epoch value either way.
    human="$(date -d "@${ts:0:10}" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "unknown time")"
    echo -e "  ${GREEN}${i})${NC} $(basename "$f")  ${DIM}(${human})${NC}"
    i=$((i+1))
  done
  echo -e "  ${YELLOW}Q)${NC} Cancel"
  echo ""

  read -rp "$(echo -e "${CYAN}?${NC} Restore which backup? [1-${#backups[@]}, default 1]: ")" choice
  if [[ "$choice" =~ ^[Qq]$ ]]; then
    warn "Cancelled — no changes made."
    return 0
  fi
  choice="${choice:-1}"

  if ! [[ "$choice" =~ ^[0-9]+$ ]] || [ "$choice" -lt 1 ] || [ "$choice" -gt "${#backups[@]}" ]; then
    error "Invalid choice."
    return 1
  fi

  local chosen="${backups[$((choice-1))]}"

  if [ "$DRY_RUN" = true ]; then
    echo -e "${DIM}[dry-run]${NC} would restore $(basename "$chosen") over ~/.zshrc"
    return 0
  fi

  if [ -f "$zshrc" ]; then
    # copied first: pruning old backups must never remove the one being restored
    cp "$chosen" "$zshrc.restore" && shell_backup_zshrc "$zshrc" || { rm -f "$zshrc.restore"; return 1; }
  fi

  if [ -f "$zshrc.restore" ]; then cat "$zshrc.restore" > "$zshrc"; rm -f "$zshrc.restore"; else cp "$chosen" "$zshrc"; fi || { error "Couldn't write ~/.zshrc"; return 1; }
  info "Restored. Run 'zsh' now (or 'source ~/.zshrc' in an existing zsh session) to pick it up."
}

