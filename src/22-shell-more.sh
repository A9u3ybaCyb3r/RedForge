# ═════════════════════════════════════════════════════════════════
# THE SAME LOOK IN BASH, TMUX AND POWERSHELL
#
# Optional companions of the zsh setup: same style, theme and $TARGET.
# One managed block per file ("# redforge-bash-start … end", tmux, pwsh)
# at the end of ~/.bashrc, ~/.tmux.conf and the PowerShell profile.
# ═════════════════════════════════════════════════════════════════
SHELL_ALSO_ALL=(bash tmux pwsh)
declare -A SHELL_ALSO_LABEL=(
  [bash]="Bash — same prompt, times, \$TARGET and helpers"
  [tmux]="tmux — status bar with your VPN IP, target and clock"
  [pwsh]="PowerShell — same prompt, typing colors, \$TARGET and helpers"
)
declare -A SHELL_ALSO_DESC=(
  [bash]="For the times you land in bash: scripts, 'bash' inside another shell, root. Adds fzf's Ctrl+R and a 50k history. Grey suggestions and colored typing stay zsh-only: bash can't do them without a big add-on."
  [tmux]="Themed status bar, windows and pane borders. The VPN IP and settarget's target are always in view, refreshed every 5 seconds. Your key bindings and other tmux settings aren't touched."
  [pwsh]="PowerShell on Linux, handy for AD work. Your theme colors commands, parameters and strings as you type. Kali's own prompt stays in the profile and comes back if you turn this off."
)
declare -A SHELL_ALSO_CMD=([bash]=bash [tmux]=tmux [pwsh]=pwsh)
declare -A SHELL_ALSO_PKG=([bash]=bash [tmux]=tmux [pwsh]=powershell)

shell_also_file() {
  case "$1" in
    bash) echo "$HOME/.bashrc" ;;
    tmux) if [ ! -e "$HOME/.tmux.conf" ] && [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf" ]; then echo "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf"; else echo "$HOME/.tmux.conf"; fi ;;
    pwsh) echo "${XDG_CONFIG_HOME:-$HOME/.config}/powershell/Microsoft.PowerShell_profile.ps1" ;;
  esac
}
shell_also_has() { grep -q "^# redforge-$1-start" "$(shell_also_file "$1")" 2>/dev/null; }
shell_also_on()  { [[ " $SHELL_ALSO " == *" $1 "* ]]; }

# rf_colors <theme> → RF_C, the theme's 10 colors as 256-color numbers
RF_C=()
rf_colors() {
  local i; read -r -a RF_C <<<"${PROMPT_THEME_COLORS[$1]:-${PROMPT_THEME_COLORS[kali-red]}}"
  for i in "${!RF_C[@]}"; do case "${RF_C[$i]}" in red) RF_C[i]=1 ;; green) RF_C[i]=2 ;; yellow) RF_C[i]=3 ;; blue) RF_C[i]=4 ;; white) RF_C[i]=7 ;; esac; done
  [ "${RF_ROOT_VARIANT:-false}" = true ] && { RF_C[0]=196; RF_C[1]=196; RF_C[7]=196; RF_C[8]=231; }
  return 0
}

# ── Bash ──
shell_bash_code() {
  local style="$PROMPT_STYLE" n i=0
  rf_colors "$PROMPT_THEME"
  echo "# style: $style · theme: $PROMPT_THEME   (change with: ./$APP_CMD shell)"
  echo 'if [[ $- == *i* ]]; then'
  cat <<'EOF'
HISTSIZE=50000 HISTFILESIZE=50000 HISTCONTROL=ignoreboth HISTTIMEFORMAT='%F %T  '
shopt -s histappend checkwinsize
if fzf --bash >/dev/null 2>&1; then eval "$(fzf --bash)"; fi
export VIRTUAL_ENV_DISABLE_PROMPT=1
EOF
  for n in $SHELL_EXTRAS_ON; do
    case "$n" in
      helpers) shell_helpers_code ;;
      zoxide)  echo 'command -v zoxide >/dev/null && eval "$(zoxide init bash)"' ;;
      eza)     shell_eza_code ;;
    esac
  done
  if [[ " $SHELL_EXTRAS_ON " == *" helpers "* ]] || [ "$style" = hud ] || shell_engage_on; then shell_target_bash_code; fi
  shell_engage_on && shell_engage_code bash
  [[ " $SHELL_EXTRAS_ON " == *" safehist "* ]] && shell_safehist_code bash
  if shell_engage_on || [[ " $SHELL_EXTRAS_ON " == *" safehist "* ]]; then shell_hist_bash_code; fi
  if [ "$style" = starship ]; then
    cat <<'EOF'
# Kali's ~/.bashrc uses PROMPT_COMMAND to rewrite itself, which would unhook Starship
[[ ${PROMPT_COMMAND-} == PROMPT_COMMAND=* ]] && PROMPT_COMMAND=
command -v starship >/dev/null 2>&1 && eval "$(starship init bash)"
EOF
  else
    # RF_FR = color, RF_BFR = the same in bold (as prompt escapes)
    for n in FR US HO PA AC SY ER; do
      printf "RF_%s='\\\\[\\\\e[0;38;5;%sm\\\\]' RF_B%s='\\\\[\\\\e[0;1;38;5;%sm\\\\]'\n" "$n" "${RF_C[$i]}" "$n" "${RF_C[$i]}"; i=$((i + 1))
    done
    echo "RF_ACN=${RF_C[4]} RF_PAN=${RF_C[3]} RF_ERN=${RF_C[6]} RF_ABG=${RF_C[7]} RF_AFG=${RF_C[8]} RF_BBG=${RF_C[9]}"
    cat <<'EOF'
RF_R='\[\e[0m\]' RF_CH='❯' RF_T0='' RF_HN='' RF_TITLE=''
(( EUID )) || RF_CH='#'
case "$TERM" in xterm*|rxvt*|alacritty|tmux*|screen*) RF_TITLE='\[\e]0;\u@\h: \w\a\]' ;; esac
rf_tunip() { ip -4 -o addr show 2>/dev/null | awk '$2 ~ /^(tun|wg)/ {split($4, s, "/"); print s[1]; exit}'; }
# Bash can't redraw a finished prompt line, so the time you pressed Enter goes to its right edge —
# or on a line of its own when the command is too long, or its length isn't known.
rf_stamp() {
  [[ $TERM == dumb ]] && return
  local h p LC_ALL=C.UTF-8; h="$(HISTTIMEFORMAT='' history 1)"; p="${PS1@P}"; p="${p##*$'\n'}"
  while [[ $p == *$'\001'*$'\002'* ]]; do p="${p%%$'\001'*}${p#*$'\002'}"; done
  while [[ $p == *$'\e['*m* ]]; do p="${p%%$'\e['*}${p#*$'\e['*m}"; done
  local n l; read -r n l <<<"$h"
  if [[ $n != "$RF_HN" && $h != *$'\n'* && $h != *[![:ascii:]]* ]] && (( ${#p} + ${#l} + 12 < COLUMNS )); then
    printf '\e7\e[1A\e[%dG\e[0;38;5;%sm%(%H:%M:%S)T\e[0m\e8' "$(( COLUMNS - 8 ))" "$RF_ACN" -1
  else printf '\e[0;38;5;%sm%(%H:%M:%S)T\n\e[0m' "$RF_ACN" -1; fi
}
# ${x:$((assignment,0)):0} expands to nothing, but starts the timer in this shell
PS0='${RF_HN:$((RF_T0=${EPOCHREALTIME/[.,]/},0)):0}$(rf_stamp)'
rf_pl() {  # bg fg text — one powerline block
  [[ -n $RF_PV ]] && PS1+="\[\e[0;48;5;$1;38;5;${RF_PV}m\]"
  PS1+="\[\e[0;1;48;5;$1;38;5;$2m\] $3 "; RF_PV=$1
}
rf_prompt() {
  local rc=$? s=0 d='' v='' e='' RF_PV=''
  if [[ -n $RF_T0 ]]; then s=$(( (${EPOCHREALTIME/[.,]/} - RF_T0) / 1000000 )); RF_T0=''; fi
  if   (( s >= 3600 )); then d="took $(( s / 3600 ))h$(( s % 3600 / 60 ))m"
  elif (( s >= 60 ));   then d="took $(( s / 60 ))m$(( s % 60 ))s"
  elif (( s >= 2 ));    then d="took ${s}s"; fi
  history -a
  RF_HN="$(HISTTIMEFORMAT='' history 1)"; read -r RF_HN _ <<<"$RF_HN"
  # names go in as '$RF_VENV', never as text: bash would run a $(…) hidden in a folder name
  RF_VENV="${VIRTUAL_ENV:-}"; RF_VENV="${RF_VENV##*/}"; [[ -n $RF_VENV ]] && v='$RF_VENV'
EOF
    case "$style" in
      classic) cat <<'EOF'
  [[ -n $v ]] && v="─$RF_BAC$v$RF_FR─" || v='──'
  [[ -n $d ]] && e="-[$RF_AC$d$RF_FR]"
  PS1="$RF_FR┌$v($RF_BUS\u$RF_SY💀$RF_BHO\h$RF_FR)-[$RF_PA\w$RF_FR]$e\n$RF_FR└─$RF_BFR"
  (( EUID )) && PS1+='$' || PS1+="$RF_BER#"
EOF
      ;;
      exegol) cat <<'EOF'
  [[ -n $v ]] && v="$RF_AC($v) "
  [[ -n $d ]] && e="$RF_AC$d "
  PS1="$RF_AC[\D{%b %d, %Y - %H:%M:%S (%Z)}] "
  (( EUID )) || PS1+="${RF_BER}root "
  PS1+="$RF_BHO\h $v$e$RF_PA\w $RF_BFR"
  (( EUID )) && PS1+='$' || PS1+="$RF_BER#"
EOF
      ;;
      hud) cat <<'EOF'
  rf_target_sync
  RF_VPN="$(rf_tunip)"
  PS1="$RF_FR┌─[$RF_AC\D{%H:%M:%S}$RF_FR]"
  [[ -n $RF_VPN ]]      && PS1+="─[${RF_US}vpn \$RF_VPN$RF_FR]"
  [[ -n ${ENGAGEMENT:-} ]] && PS1+="─[$RF_BAC\$ENGAGEMENT${RF_REC_ON:+ $RF_ER●}$RF_FR]"
  [[ -n ${TARGET:-} ]]  && PS1+="─[${RF_BER}target \$TARGET$RF_FR]"
  [[ -n $v ]]           && PS1+="─[$RF_AC$v$RF_FR]"
  [[ -n $d ]]           && PS1+="─[$RF_AC$d$RF_FR]"
  PS1+="\n$RF_FR└─($RF_BUS\u$RF_SY💀$RF_BHO\h$RF_FR)─[$RF_PA\w$RF_FR]"
  (( rc )) && PS1+="─[$RF_ER✘ $rc$RF_FR]"
  PS1+="─$RF_BFR"; (( EUID )) && PS1+='$' || PS1+="$RF_BER#"
EOF
      ;;
      minimal) cat <<'EOF'
  PS1=''; (( EUID )) || PS1="${RF_BER}root "
  (( rc ))    && PS1+="$RF_ER✘ $rc "
  [[ -n $d ]] && PS1+="$RF_AC$d "
  [[ -n $v ]] && PS1+="$RF_AC$v "
  PS1+="$RF_BPA\w "
  (( rc )) && PS1+="$RF_ER$RF_CH" || PS1+="$RF_US$RF_CH"
EOF
      ;;
      powerline) cat <<'EOF'
  PS1=''
  rf_pl "$RF_ABG" "$RF_AFG" '\u💀\h'
  rf_pl "$RF_BBG" "$RF_PAN" '\w'
  [[ -n $v ]] && rf_pl "$RF_ACN" 16 "$v"
  (( rc ))    && rf_pl "$RF_ERN" 231 "✘ $rc"
  [[ -n $d ]] && rf_pl "$RF_BBG" "$RF_ACN" "$d"
  PS1+="\[\e[0;38;5;${RF_PV}m\]\n"
  (( rc )) && PS1+="$RF_BER$RF_CH" || PS1+="$RF_BUS$RF_CH"
EOF
      ;;
    esac
    cat <<'EOF'
  PS1="$RF_TITLE$PS1$RF_R "
}
# an array entry, because Kali's ~/.bashrc overwrites the plain variable after the first prompt
[[ " ${PROMPT_COMMAND[*]-} " == *" rf_prompt "* ]] || PROMPT_COMMAND+=(rf_prompt)
EOF
  fi
  shell_engage_on && shell_engage_tail bash
  echo "fi"
}

# settarget/unsettarget for bash: same file and rules as shell_target_code
shell_target_bash_code() { cat <<'EOF'
# $TARGET is shared by every open terminal (zsh, bash, PowerShell) until you log out
RF_TFILE="/run/user/${SUDO_UID:-$UID}"
if [[ -d $RF_TFILE ]]; then RF_TFILE+=/redforge-target; else RF_TFILE="$HOME/.cache/redforge-target"; fi
rf_target_ok() { local re='^[][A-Za-z0-9_.:/][][A-Za-z0-9_.:/%,-]*$'; [[ $1 =~ $re ]]; }
rf_target_sync() {   # RF_TARGET_SHARED = the shared value this shell saw last
  typeset -f rf_engage_sync >/dev/null && rf_engage_sync
  [[ -n ${RF_TARGET_HERE:-} ]] && return 0
  local t=''
  [[ -f $RF_TFILE && -r $RF_TFILE ]] && t="$(<"$RF_TFILE")"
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
  if [[ -z ${1:-} ]]; then rf_target_sync; echo "TARGET=${TARGET:-(not set)}   usage: settarget [--here] <ip|host|range|url>"; return 0; fi
  rf_target_ok "$1" || { printf "settarget: '%s' doesn't look like an IP, host name, range or URL\n" "$1" >&2; return 1; }
  if [[ -z $here && $UID -eq 0 && -n ${SUDO_UID:-} ]]; then here=1; echo "(root shell: set here only — run settarget as your user to set it everywhere)"; fi
  if [[ -n $here ]]; then RF_TARGET_HERE=1; export TARGET="$1"; echo "TARGET=$TARGET  (this terminal only)"; return 0; fi
  mkdir -p "${RF_TFILE%/*}" && ( umask 077; printf '%s\n' "$1" > "$RF_TFILE.$$" ) && mv -f "$RF_TFILE.$$" "$RF_TFILE" || return 1
  unset RF_TARGET_HERE; export TARGET="$1" RF_TARGET_SHARED="$1"
  typeset -f rf_engage_target >/dev/null && rf_engage_target "$1"
  echo "TARGET=$TARGET  (all terminals, until you log out)"
}
unsettarget() {
  if [[ -n ${RF_TARGET_HERE:-} ]]; then unset RF_TARGET_HERE TARGET RF_TARGET_SHARED; rf_target_sync
  elif [[ $UID -eq 0 && -n ${SUDO_UID:-} ]]; then unset TARGET
  else rm -f "$RF_TFILE"; unset TARGET RF_TARGET_SHARED; typeset -f rf_engage_target >/dev/null && rf_engage_target ""; fi
  return 0
}
rf_target_sync
# read it again right before each command, unless you use bash's DEBUG trap for something yourself
[[ -z $(trap -p DEBUG) ]] && trap 'RF_ARG=$_; [[ -n ${COMP_LINE-} ]] || rf_target_sync; : "$RF_ARG"' DEBUG   # ends with : to keep $_
EOF
}

# ── tmux ──
RF_TMUX_OPTS=(status-interval status-style status-left status-left-length status-right status-right-length
  window-status-format window-status-current-format window-status-separator pane-border-style pane-active-border-style message-style mode-style)
shell_tmux_script() { echo "${XDG_CONFIG_HOME:-$HOME/.config}/redforge/tmux-status.sh"; }
shell_tmux_code() {
  rf_colors "$PROMPT_THEME"
  local fr="colour${RF_C[0]}" pa="colour${RF_C[3]}" ac="colour${RF_C[4]}" abg="colour${RF_C[7]}" afg="colour${RF_C[8]}" bbg="colour${RF_C[9]}" s
  s="$(shell_tmux_script)"; [[ $s == "$HOME/"* ]] && s="\~/${s#"$HOME"/}"   # survives a username change
  cat <<EOF
# theme: $PROMPT_THEME   (change with: ./$APP_CMD shell)
set -g status-interval 5
set -g status-style "bg=$bbg,fg=$pa"
set -g status-left-length 30
set -g status-left "#[bg=$abg,fg=$afg,bold] #S #[default] "
set -g window-status-separator ""
set -g window-status-format " #I:#W#F "
set -g window-status-current-format "#[bg=$ac,fg=colour16,bold] #I:#W#F #[default]"
set -g status-right-length 100
set -g status-right "#(sh $s)#[fg=$ac] %H:%M #[bg=$abg,fg=$afg,bold] #h "
set -g pane-border-style "fg=colour240"
set -g pane-active-border-style "fg=$fr"
set -g message-style "bg=$abg,fg=$afg"
set -g mode-style "bg=$ac,fg=colour16"
EOF
}
shell_tmux_status_code() {
  rf_colors "$PROMPT_THEME"
  cat <<EOF
#!/bin/sh
# Written by RedForge for tmux's status bar: the VPN IP and settarget's target.
us=colour${RF_C[1]} ac=colour${RF_C[4]} er=colour${RF_C[6]}
EOF
  cat <<'EOF'
ip=$(ip -4 -o addr show 2>/dev/null | awk '$2 ~ /^(tun|wg)/ {split($4, s, "/"); print s[1]; exit}')
f=/run/user/$(id -u); if [ -d "$f" ]; then f=$f/redforge-target; else f=$HOME/.cache/redforge-target; fi
t=; [ -f "$f" ] && [ -r "$f" ] && t=$(head -n 1 "$f" | cut -c1-60)
case "$t" in *[!][A-Za-z0-9_.:/%,-]*) t= ;; esac   # nothing tmux could read as a format
e="${f%target}engage"; n=; l=
[ -f "$e" ] && [ -r "$e" ] && { n=$(sed -n 1p "$e" | cut -c1-40); l=$(sed -n 4p "$e"); }
case "$n" in *[!A-Za-z0-9._-]*) n= ;; esac
[ -n "$ip" ] && printf '#[fg=%s] vpn %s ' "$us" "$ip"
if [ -n "$n" ]; then printf '#[fg=%s,bold] %s#[nobold] ' "$ac" "$n"; [ "$l" = yes ] && printf '#[fg=%s]● ' "$er"; fi
[ -n "$t" ] && printf '#[fg=%s,bold] target %s #[nobold]' "$er" "$t"
exit 0
EOF
}
shell_tmux_running() { command -v tmux >/dev/null 2>&1 && tmux list-sessions >/dev/null 2>&1; }

# ── PowerShell ──
rf_sgr() {  # "fg=231,bold" → 38;5;231;1
  local out="" p IFS=,
  for p in $1; do
    case "$p" in
      fg=green) p=2 ;; fg=yellow) p=3 ;; fg=blue) p=4 ;; fg=red) p=1 ;; fg=white) p=7 ;; fg=*) p="${p#fg=}" ;;
      bold) out+=";1"; continue ;; underline) out+=";4"; continue ;; *) continue ;;
    esac
    out+=";38;5;$p"
  done
  printf '%s' "${out#;}"
}
shell_pwsh_code() {
  local style="$PROMPT_STYLE" line helpers=false
  [[ " $SHELL_EXTRAS_ON " == *" helpers "* ]] && helpers=true
  declare -A H=()
  while IFS= read -r line; do H[${line%%=*}]="${line#*=}"; done < <(prompt_hl_styles "$PROMPT_THEME")
  rf_colors "$PROMPT_THEME"
  cat <<EOF
# style: $style · theme: $PROMPT_THEME   (change with: ./$APP_CMD shell)
\$env:VIRTUAL_ENV_DISABLE_PROMPT = '1'
if (Get-Module PSReadLine) {
  Set-PSReadLineOption -Colors @{
    Command = "\`e[$(rf_sgr "${H[command]}")m"; Parameter = "\`e[$(rf_sgr "${H[single-hyphen-option]}")m"; String = "\`e[$(rf_sgr "${H[single-quoted-argument]}")m"
    Operator = "\`e[$(rf_sgr "${H[commandseparator]}")m"; Keyword = "\`e[$(rf_sgr "${H[reserved-word]}")m"; Variable = "\`e[38;5;${RF_C[4]}m"
    Comment = "\`e[38;5;242m"; Error = "\`e[1;38;5;196m"; InlinePrediction = "\`e[$(rf_sgr "${H[ghost]}")m"
  }
}
EOF
  if [ "$helpers" = true ]; then cat <<'EOF'
# pentest helpers
function global:myip  { & sh -c "ip -4 -o addr show | awk '`$2 != \`"lo\`" {split(`$4, s, \`"/\`"); printf \`"%-10s %s\n\`", `$2, s[1]}'" }
function global:tunip { rf_tunip }
function global:serve  { param([int]$Port = 8000) $ip = rf_tunip; if (-not $ip) { $ip = (& hostname -I).Split(' ')[0] }; "serving $PWD on http://${ip}:$Port/"; & python3 -m http.server $Port }
function global:listen { param([int]$Port = 4444) if (Get-Command rlwrap -ErrorAction Ignore) { & rlwrap -cAr nc -lvnp $Port } else { & nc -lvnp $Port } }
EOF
  fi
  [[ " $SHELL_EXTRAS_ON " == *" zoxide "* ]] && echo 'if (Get-Command zoxide -ErrorAction Ignore) { Invoke-Expression (& { (zoxide init powershell | Out-String) }) }'
  cat <<'EOF'
function global:rf_tunip { foreach ($l in (& ip -4 -o addr show 2>$null)) { if ($l -match '^\d+:\s+(tun|wg)\S*\s+inet\s+([\d.]+)') { return $Matches[2] } } }
EOF
  if [ "$helpers" = true ] || [ "$style" = hud ] || shell_engage_on; then cat <<'EOF'
# $TARGET (and $env:TARGET) is shared by every open terminal (zsh, bash, PowerShell) until you log out
$global:RF_TFile = "/run/user/$(& id -u)"
$global:RF_TFile = if (Test-Path $RF_TFile) { "$RF_TFile/redforge-target" } else { "$HOME/.cache/redforge-target" }
$global:RF_THere = $false; $global:RF_TOk = '^[\]\[A-Za-z0-9_.:/][\]\[A-Za-z0-9_.:/%,-]*\z'
function global:rf_target_set($t) { if ($t) { $env:TARGET = $t } else { Remove-Item Env:TARGET -ErrorAction Ignore }; $global:TARGET = $t }
function global:rf_target_sync {
  if ($global:RF_EngOn) { rf_engage_sync }
  if ($global:RF_THere) { return }
  $t = ''; try { $t = [IO.File]::ReadAllText($global:RF_TFile).Trim() } catch { }
  if ($t -ceq "$env:RF_TARGET_SHARED") { if ($env:TARGET) { $global:TARGET = $env:TARGET }; return }
  if (-not $t) { if ($env:TARGET -ceq $env:RF_TARGET_SHARED) { rf_target_set $null }; Remove-Item Env:RF_TARGET_SHARED -ErrorAction Ignore }
  elseif ($t -cmatch $global:RF_TOk) { rf_target_set $t; $env:RF_TARGET_SHARED = $t }
}
function global:settarget {
  param([Parameter(Position = 0)][string]$Target, [switch]$Here)
  if ($Target -eq '--here') { $Here = $true; $Target = "$args" }
  if (-not $Target) { rf_target_sync; "TARGET=$(if ($env:TARGET) { $env:TARGET } else { '(not set)' })   usage: settarget [-Here] <ip|host|range|url>"; return }
  if ($Target -cnotmatch $global:RF_TOk) { Write-Error "settarget: '$Target' doesn't look like an IP, host name, range or URL"; return }
  if ($Here) { $global:RF_THere = $true; rf_target_set $Target; "TARGET=$Target  (this terminal only)"; return }
  $dir = Split-Path $global:RF_TFile; if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir | Out-Null }
  $tmp = "$($global:RF_TFile).$PID"
  [IO.File]::WriteAllText($tmp, ''); & chmod 600 $tmp; [IO.File]::WriteAllText($tmp, "$Target`n"); [IO.File]::Move($tmp, $global:RF_TFile, $true)
  $global:RF_THere = $false; rf_target_set $Target; $env:RF_TARGET_SHARED = $Target
  if ($global:RF_EngOn) { rf_engage_target $Target }
  "TARGET=$Target  (all terminals, until you log out)"
}
function global:unsettarget {
  if ($global:RF_THere) { $global:RF_THere = $false; rf_target_set $null; Remove-Item Env:RF_TARGET_SHARED -ErrorAction Ignore; rf_target_sync; return }
  Remove-Item $global:RF_TFile -ErrorAction Ignore; rf_target_set $null; Remove-Item Env:RF_TARGET_SHARED -ErrorAction Ignore
  if ($global:RF_EngOn) { rf_engage_target '' }
}
rf_target_sync
EOF
    shell_engage_on && shell_engage_pwsh_code
  else echo 'function global:rf_target_sync { }'; fi
  [[ " $SHELL_EXTRAS_ON " == *" safehist "* ]] && shell_safehist_pwsh_code
  if [ "$style" = starship ]; then
    echo 'if (Get-Command starship -ErrorAction Ignore) { Invoke-Expression (& starship init powershell | Out-String) }'
    return 0
  fi
  echo "\$global:RF_C = @{ FR = ${RF_C[0]}; US = ${RF_C[1]}; HO = ${RF_C[2]}; PA = ${RF_C[3]}; AC = ${RF_C[4]}; SY = ${RF_C[5]}; ER = ${RF_C[6]}; ABG = ${RF_C[7]}; AFG = ${RF_C[8]}; BBG = ${RF_C[9]} }"
  cat <<'EOF'
$global:RF_Stamp = $false; $global:RF_Rc = 0; $global:RF_Dur = ''; $global:RF_Last = -1; $global:RF_Fits = $false
function global:rf_c($Name, $Text, [switch]$Bold) { "`e[0;$(if ($Bold) { '1;' })38;5;$($global:RF_C[$Name])m$Text" }
function global:rf_pl($Bg, $Fg, $Text) {
  $o = ''; if ($null -ne $global:RF_Prev) { $o = "`e[0;48;5;${Bg};38;5;$($global:RF_Prev)m`u{e0b0}" }
  $global:RF_Prev = $Bg; "$o`e[0;1;48;5;${Bg};38;5;${Fg}m $Text "
}
function global:prompt {
  $ok = $?; $code = $global:LASTEXITCODE
  if (-not $global:RF_Stamp) {   # not when Enter redraws it: that must keep the last command's result
    $global:RF_Rc = if ($ok) { 0 } elseif ($code) { $code } else { 1 }
    $global:RF_Dur = ''
    $h = Get-History -Count 1
    if ($h -and $h.Id -ne $global:RF_Last) {
      $global:RF_Last = $h.Id; $t = $h.EndExecutionTime - $h.StartExecutionTime
      if ($t.TotalSeconds -ge 3600) { $global:RF_Dur = "took $([int][math]::Floor($t.TotalHours))h$($t.Minutes)m" }
      elseif ($t.TotalSeconds -ge 60) { $global:RF_Dur = "took $($t.Minutes)m$($t.Seconds)s" }
      elseif ($t.TotalSeconds -ge 2) { $global:RF_Dur = "took $($t.Seconds)s" }
    }
    rf_target_sync
  }
  $rc = $global:RF_Rc; $d = $global:RF_Dur; $now = Get-Date
  $st = if ($global:RF_Stamp) { $now.ToString('HH:mm:ss') } else { '' }
  $u = [Environment]::UserName; $m = [Environment]::MachineName.Split('.')[0]; $root = $u -eq 'root'
  $p = $PWD.Path; if ($p -ceq $HOME) { $p = '~' } elseif ($p.StartsWith("$HOME/")) { $p = '~' + $p.Substring($HOME.Length) }
  $v = if ($env:VIRTUAL_ENV) { Split-Path $env:VIRTUAL_ENV -Leaf } else { '' }
  $ch = if ($root) { '#' } else { '❯' }
EOF
  case "$style" in
    classic) cat <<'EOF'
  $o = (rf_c FR '┌') + $(if ($v) { (rf_c FR '─') + (rf_c AC $v -Bold) + (rf_c FR '─') } else { '──' }) + '(' + (rf_c US $u -Bold) + (rf_c SY '💀') + (rf_c HO $m -Bold) + (rf_c FR ')-[') + (rf_c PA $p) + (rf_c FR ']')
  if ($d)  { $o += '-[' + (rf_c AC $d) + (rf_c FR ']') }
  if ($st) { $o += '-[' + (rf_c AC $st) + (rf_c FR ']') }
  $o += "`n" + (rf_c FR '└─') + $(if ($root) { rf_c ER 'PS#' -Bold } else { rf_c FR 'PS>' -Bold })
EOF
    ;;
    exegol) cat <<'EOF'
  $o = (rf_c AC "[$($now.ToString('MMM dd, yyyy - HH:mm:ss')) ($global:RF_Zone)] ") + $(if ($root) { rf_c ER 'root ' -Bold }) + (rf_c HO "$m " -Bold)
  if ($v) { $o += rf_c AC "($v) " }
  if ($d) { $o += rf_c AC "$d " }
  $o += (rf_c PA "$p ") + $(if ($root) { rf_c ER 'PS#' -Bold } else { rf_c FR 'PS>' -Bold })
EOF
    ;;
    hud) cat <<'EOF'
  $o = (rf_c FR '┌─[') + (rf_c AC $now.ToString('HH:mm:ss')) + (rf_c FR ']')
  if (-not $global:RF_Stamp) { $global:RF_Vpn = rf_tunip }
  if ($global:RF_Vpn) { $o += '─[' + (rf_c US "vpn $($global:RF_Vpn)") + (rf_c FR ']') }
  if ($env:ENGAGEMENT) { $o += '─[' + (rf_c AC $env:ENGAGEMENT -Bold) + (rf_c FR ']') }
  if ($env:TARGET)    { $o += '─[' + (rf_c ER "target $env:TARGET" -Bold) + (rf_c FR ']') }
  if ($v) { $o += '─[' + (rf_c AC $v) + (rf_c FR ']') }
  if ($d) { $o += '─[' + (rf_c AC $d) + (rf_c FR ']') }
  $o += "`n" + (rf_c FR '└─(') + (rf_c US $u -Bold) + (rf_c SY '💀') + (rf_c HO $m -Bold) + (rf_c FR ')─[') + (rf_c PA $p) + (rf_c FR ']')
  if ($rc) { $o += '─[' + (rf_c ER "✘ $rc") + (rf_c FR ']') }
  $o += '─' + $(if ($root) { rf_c ER 'PS#' -Bold } else { rf_c FR 'PS>' -Bold })
EOF
    ;;
    minimal) cat <<'EOF'
  $o = $(if ($st) { rf_c AC "$st " }) + $(if ($root) { rf_c ER 'root ' -Bold }) + $(if ($rc) { rf_c ER "✘ $rc " }) + $(if ($d) { rf_c AC "$d " }) + $(if ($v) { rf_c AC "$v " })
  $o += (rf_c FR 'PS ') + (rf_c PA "$p " -Bold) + $(if ($rc) { rf_c ER $ch } else { rf_c US $ch })
EOF
    ;;
    powerline) cat <<'EOF'
  $c = $global:RF_C; $global:RF_Prev = $null
  $o = (rf_pl $c.ABG $c.AFG "$u💀$m") + (rf_pl $c.BBG $c.PA $p)
  if ($v)  { $o += rf_pl $c.AC 16 $v }
  if ($rc) { $o += rf_pl $c.ER 231 "✘ $rc" }
  if ($d)  { $o += rf_pl $c.BBG $c.AC $d }
  if ($st) { $o += rf_pl $c.BBG $c.PA $st }
  $o += "`e[0;38;5;$($global:RF_Prev)m`u{e0b0}`n" + (rf_c FR 'PS ') + $(if ($rc) { rf_c ER $ch -Bold } else { rf_c US $ch -Bold })
EOF
    ;;
  esac
  cat <<'EOF'
  # redrawing on Enter needs a prompt that doesn't wrap, with room for the time
  $w = 80; try { $w = [Console]::WindowWidth } catch { }
  $global:RF_Fits = -not (($o -replace '\e\[[\d;]*m', '') -split "`n" | Where-Object { $_.Length + 14 -ge $w })
  $global:LASTEXITCODE = $code
  "`e]0;PS ${u}@${m}: $p`a$o`e[0m "
}
EOF
  [ "$style" = exegol ] && echo '$global:RF_Zone = (& date +%Z)'
  case "$style" in classic|hud|powerline) line=1 ;; *) line=0 ;; esac
  cat <<EOF
if (Get-Module PSReadLine) {
  Set-PSReadLineOption -ExtraPromptLineCount $line
EOF
  cat <<'EOF'
  # stamp the prompt with the time you press Enter, and pick up a target set in another terminal
  Set-PSReadLineKeyHandler -Key Enter -BriefDescription RedForgeEnter -Description 'Stamp the time, then run the command' -ScriptBlock {
    $line = $null; $cur = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cur)
    rf_target_sync
    if ($line.Trim() -and $global:RF_Fits -and -not $line.Contains("`n")) {
      $global:RF_Stamp = $true
      try { [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt() } finally { $global:RF_Stamp = $false }
    }
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
  }
}
EOF
}

# ── write / remove ──
shell_also_write() {  # bash|tmux|pwsh
  local t="$1" f code s
  f="$(shell_also_file "$t")"
  code="$("shell_${t}_code")"
  if [ "$t" = bash ] && ! bash -n <<<"$code" 2>/dev/null; then error "The Bash block doesn't parse — ~/.bashrc wasn't changed."; return 1; fi
  mkdir -p "$(dirname "$f")" || return 1
  if [ -s "$f" ]; then shell_backup_zshrc "$f" || return 1; else touch "$f" || return 1; fi
  shell_strip_legacy "$f"
  { echo ""; echo "# redforge-$t-start"; printf '%s\n' "$code"; echo "# redforge-$t-end"; } >> "$f" || return 1
  if [ "$t" = tmux ]; then
    s="$(shell_tmux_script)"; mkdir -p "$(dirname "$s")" && shell_tmux_status_code > "$s"
    if shell_tmux_running; then
      s="$(mktemp)"; printf '%s\n' "$code" > "$s"
      tmux source-file "$s" 2>/dev/null && note "Your running tmux sessions have the new status bar already."
      rm -f "$s"
    fi
  fi
  info "${SHELL_ALSO_LABEL[$t]%% —*}: ${f/#$HOME/\~}"
}
shell_also_remove() {  # bash|tmux|pwsh
  local t="$1" f o
  shell_also_has "$t" || return 0
  f="$(shell_also_file "$t")"
  shell_backup_zshrc "$f" || return 1
  shell_strip_legacy "$f"
  [ -s "$f" ] || [ -L "$f" ] || rm -f "$f"
  if [ "$t" = tmux ]; then
    rm -f "$(shell_tmux_script)"
    if shell_tmux_running; then
      for o in "${RF_TMUX_OPTS[@]}"; do tmux set -gu "$o" 2>/dev/null; done
      [ -f "$f" ] && tmux source-file "$f" 2>/dev/null
    fi
  fi
  info "${SHELL_ALSO_LABEL[$t]%% —*}: RedForge's part is out of ${f/#$HOME/\~}"
}
# Bring all three in line with SHELL_ALSO: write the chosen ones, take RedForge out of the others
shell_also_apply() {
  local t keep=""
  if [ "$DRY_RUN" = true ]; then
    for t in "${SHELL_ALSO_ALL[@]}"; do
      if shell_also_on "$t"; then echo -e "${DIM}[dry-run]${NC} would write the same look to $(shell_also_file "$t") (backup first)"
      elif shell_also_has "$t"; then echo -e "${DIM}[dry-run]${NC} would take RedForge's part out of $(shell_also_file "$t") (backup first)"; fi
    done
    return 0
  fi
  for t in "${SHELL_ALSO_ALL[@]}"; do
    if ! shell_also_on "$t"; then shell_also_remove "$t"; continue; fi
    if ! command -v "${SHELL_ALSO_CMD[$t]}" >/dev/null 2>&1; then warn "${SHELL_ALSO_LABEL[$t]%% —*} isn't installed — skipped."; continue; fi
    shell_also_write "$t" && keep+="${keep:+ }$t" || warn "${SHELL_ALSO_LABEL[$t]%% —*} wasn't set up."
  done
  SHELL_ALSO="$keep"
  shell_conf_save
}

shell_pick_also() {
  local t on st i got=""
  ui_reset; UI_HDRFN=ui_header_prompt_preview; UI_PICKER=""; UI_TITLE="4/4  Same look in…"
  _RF_PV_STYLE="$PROMPT_STYLE"; _RF_PV_THEME="$PROMPT_THEME"
  for t in "${SHELL_ALSO_ALL[@]}"; do
    st=""; command -v "${SHELL_ALSO_CMD[$t]}" >/dev/null 2>&1 || st="will be installed"
    if [ "$SHELL_ALSO_SET" = true ]; then shell_also_on "$t" && on=1 || on=0
    else [ -z "$st" ] && on=1 || on=0; fi     # first time: whatever this machine already has
    ui_item "${SHELL_ALSO_LABEL[$t]}" "$t" "${SHELL_ALSO_DESC[$t]}" "$st" "$DIM" "$on"
  done
  UI_MODE=multi; UI_HINT="↑↓ move · space tick · enter apply · esc back"
  ui_run
  [ "$UI_RET" = enter ] || return 1
  for ((i = 0; i < UI_N; i++)); do [ "${UI_SEL[$i]}" = 1 ] && got+="${UI_VAL[$i]} "; done
  SHELL_ALSO="${got% }"; SHELL_ALSO_SET=true
}
