# ═════════════════════════════════════════════════════════════════
# VPN DROP WARNING, AND THEME COLORS FOR ls, fzf AND bat
# ═════════════════════════════════════════════════════════════════

# ── VPN ──
# Once a prompt or the tmux bar has seen a VPN up, a small file remembers it. No VPN while that file
# is there = it dropped. The file holds this boot's id, so a leftover never warns after a reboot.
shell_vpn_code() { cat <<'EOF'
# first IPv4 of tun0 (OpenVPN) or the first wg*/tun* interface — empty when no VPN is up
rf_tunip() {
  [[ -n ${RF_FAKE_TUN:-} ]] && { printf '%s' "$RF_FAKE_TUN"; return; }
  ip -4 -o addr show 2>/dev/null | awk '$2 ~ /^(tun|wg)/ {split($4, s, "/"); printf "%s", s[1]; exit}'
}
RF_VFILE="/run/user/${SUDO_UID:-$UID}"
if [[ -d $RF_VFILE ]]; then RF_VFILE+=/redforge-vpn; else RF_VFILE="$HOME/.cache/redforge-vpn"; fi
rf_vpn() {   # RF_VPN = your address or nothing; RF_VPN_LOST = 1 when a VPN was up and is gone
  local b='' s=''
  RF_VPN="$(rf_tunip)" RF_VPN_LOST=''
  [[ -n ${RF_FAKE_TUN:-} ]] && return 0
  { read -r b < /proc/sys/kernel/random/boot_id; read -r s < "$RF_VFILE"; } 2>/dev/null
  if [[ -z $RF_VPN ]]; then [[ -n $s && $s == "$b" ]] && RF_VPN_LOST=1
  elif [[ $s != "$b" && ! ( $UID -eq 0 && -n ${SUDO_UID:-} ) ]]; then
    { mkdir -p "${RF_VFILE%/*}" && printf '%s\n' "$b" >| "$RF_VFILE"; } 2>/dev/null
  fi
  return 0
}
vpnok() {   # "I disconnected on purpose"
  rf_vpn
  if [[ -n $RF_VPN ]]; then echo "The VPN is up ($RF_VPN)."
  else command rm -f "$RF_VFILE" && echo "OK, no warning until a VPN has been up again."; fi
}
EOF
}
# The same for sh (tmux's status bar, Starship): sets f (the file), b (this boot) and s (what the file holds)
shell_vpn_sh() { cat <<'EOF'
f=/run/user/${SUDO_UID:-$(id -u)}; if [ -d "$f" ]; then f=$f/redforge-vpn; else f=$HOME/.cache/redforge-vpn; fi
b=; s=; read -r b < /proc/sys/kernel/random/boot_id; [ -r "$f" ] && read -r s < "$f"
EOF
}
shell_vpn_pwsh_code() { cat <<'EOF'
function global:rf_tunip { foreach ($l in (& ip -4 -o addr show 2>$null)) { if ($l -match '^\d+:\s+(tun|wg)\S*\s+inet\s+([\d.]+)') { return $Matches[2] } } }
$global:RF_VFile = "/run/user/$(& id -u)"
$global:RF_VFile = if (Test-Path $RF_VFile) { "$RF_VFile/redforge-vpn" } else { "$HOME/.cache/redforge-vpn" }
function global:rf_vpn {   # RF_VpnLost = a VPN was up and is gone
  $global:RF_Vpn = rf_tunip; $global:RF_VpnLost = $false
  try {
    $b = [IO.File]::ReadAllText('/proc/sys/kernel/random/boot_id').Trim()
    $s = if ([IO.File]::Exists($global:RF_VFile)) { [IO.File]::ReadAllText($global:RF_VFile).Trim() } else { '' }
    if (-not $global:RF_Vpn) { $global:RF_VpnLost = $s -and $s -ceq $b }
    elseif ($s -cne $b) { $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($global:RF_VFile)); [IO.File]::WriteAllText($global:RF_VFile, "$b`n") }
  } catch { }
}
function global:vpnok {   # "I disconnected on purpose"
  rf_vpn
  if ($global:RF_Vpn) { "The VPN is up ($($global:RF_Vpn))." }
  else { Remove-Item -LiteralPath $global:RF_VFile -ErrorAction Ignore; 'OK, no warning until a VPN has been up again.' }
}
EOF
}

# ── ls, fzf and bat in the theme's colors ──
shell_toolcolors_on() { [[ " $SHELL_EXTRAS_ON " == *" toolcolors "* ]]; }
# Sets RF_T (color codes like 1;38;5;46) from the theme. As when typing, red only means trouble.
shell_toolcolors_pick() {
  declare -A H=(); local line x n t="$PROMPT_THEME"
  while IFS= read -r line; do H[${line%%=*}]="${line#*=}"; done < <(prompt_hl_styles "$t")
  rf_colors "$t"; [ "$t" = custom ] && t="$CUSTOM_BASE"
  declare -gA RF_T=()
  RF_T[exe]="$(rf_sgr "${H[command]}")"; RF_T[str]="$(rf_sgr "${H[single-quoted-argument]}")"; RF_T[dir]="$(rf_sgr "${H[commandseparator]}")"
  RF_T[link]="38;5;${RF_C[4]}"; ! color_is_red "${RF_C[4]}" || RF_T[link]="38;5;45"
  case "$t:${RF_T[dir]}" in
    matrix:"38;5;226;1") RF_T[dir]="38;5;118;1" ;;   # yellow is for links there
    ghost:*) RF_T[dir]="38;5;231;1"; RF_T[exe]="4;38;5;252" ;;
  esac
  RF_T[arch]="38;5;213"; [ "$t" = ghost ] && RF_T[arch]="38;5;245"
  for x in "${RF_C[2]}" "${RF_C[5]}" "${RF_C[1]}"; do   # archives: a theme color that isn't used yet
    color_is_red "$x" || [ "$x" = 231 ] || [ "$x" = 7 ] && continue
    for n in exe str dir link; do [[ ";${RF_T[$n]};" == *";38;5;$x;"* ]] && continue 2; done
    RF_T[arch]="38;5;$x"; break
  done
  RF_T[loot]="1;4;${RF_T[link]}"; RF_T[err]="38;5;${RF_C[6]}"
}
shell_ls_colors() {
  local e out="rs=0:di=${RF_T[dir]}:ln=${RF_T[link]}:ex=${RF_T[exe]}:or=${RF_T[err]};9:mi=${RF_T[err]}:so=38;5;176:pi=38;5;176:do=38;5;176:bd=38;5;214;1:cd=38;5;214:su=38;5;231;48;5;160:sg=38;5;16;48;5;214:st=38;5;231;48;5;25"
  out+=":ow=38;5;16;48;5;${RF_C[4]}:tw=38;5;16;48;5;${RF_C[4]}"   # anyone can write there
  for e in tar tgz gz bz2 xz zst 7z zip rar deb rpm jar war iso cab msi ova vmdk vhd vhdx; do out+=":*.$e=${RF_T[arch]}"; done
  for e in .kdbx .pem .key .ppk .pfx .p12 .ovpn .ccache .kirbi .keytab .dit id_rsa id_ed25519 id_ecdsa; do out+=":*$e=${RF_T[loot]}"; done
  printf '%s' "$out"
}
shell_eza_colors() {
  printf '%s' "da=38;5;244:sn=${RF_T[link]}:sb=${RF_T[link]}:uu=${RF_T[exe]}:gu=${RF_T[exe]}:un=${RF_T[err]}:gn=${RF_T[err]}:ga=${RF_T[exe]}:gm=${RF_T[link]}:gd=${RF_T[err]}"
}
shell_fzf_colors() {
  local ac="${RF_C[4]}" pt; pt="${RF_T[exe]##*38;5;}"; pt="${pt%%;*}"
  printf '%s' "--color=fg:-1,bg:-1,hl:$ac,fg+:231,bg+:${RF_C[9]},hl+:$ac,prompt:${RF_C[0]},pointer:$pt,marker:$pt,spinner:$ac,info:244,border:${RF_C[0]},header:${RF_C[3]},gutter:-1"
}
shell_toolcolors_code() {  # zsh|bash|pwsh
  shell_toolcolors_pick
  if [ "$1" = pwsh ]; then
    cat <<EOF
# ls, fzf and bat in the theme's colors
\$env:LS_COLORS = '$(shell_ls_colors)'
\$env:EZA_COLORS = '$(shell_eza_colors)'
\$env:BAT_THEME = 'RedForge'
\$global:RF_Fzf = '$(shell_fzf_colors)'
if (-not "\$env:FZF_DEFAULT_OPTS".Contains(\$RF_Fzf)) { \$env:FZF_DEFAULT_OPTS = "\$env:FZF_DEFAULT_OPTS \$RF_Fzf".Trim() }
if (\$PSStyle.FileInfo) { \$PSStyle.FileInfo.Directory = "\`e[${RF_T[dir]}m"; \$PSStyle.FileInfo.SymbolicLink = "\`e[${RF_T[link]}m"; \$PSStyle.FileInfo.Executable = "\`e[${RF_T[exe]}m" }
EOF
    return
  fi
  cat <<EOF
# ls, fzf and bat in the theme's colors
export LS_COLORS='$(shell_ls_colors)'
export EZA_COLORS='$(shell_eza_colors)'
export BAT_THEME=RedForge
RF_FZF='$(shell_fzf_colors)'
[[ " \${FZF_DEFAULT_OPTS:-} " == *" \$RF_FZF "* ]] || export FZF_DEFAULT_OPTS="\${FZF_DEFAULT_OPTS:+\$FZF_DEFAULT_OPTS }\$RF_FZF"
EOF
  [ "$1" = zsh ] && echo "zstyle ':completion:*' list-colors \"\${(s.:.)LS_COLORS}\"   # the Tab menu too"
  shell_bat_sync_code
  echo "rf_bat_sync"
}
# bat only reads themes from a cache, and refuses to run with a cache made by another version of bat.
# So every new shell checks (about 2 ms) whether bat changed, and rebuilds the cache when it did.
shell_bat_sync_code() { cat <<'EOF'
rf_bat_sync() {
  local c="${XDG_CACHE_HOME:-$HOME/.cache}/bat" m='' o=''
  m="$(sh -c 'b=$(command -v batcat || command -v bat) && stat -Lc "%n %Y %s" "$b"' 2>/dev/null)"
  [[ -n $m ]] || return 0
  { read -r o < "$c/redforge"; } 2>/dev/null
  [[ $o == "$m" && -s $c/themes.bin ]] && return 0
  sh -c 'b=$(command -v batcat || command -v bat) && "$b" cache --build' >/dev/null 2>&1
  { mkdir -p "$c" && printf '%s\n' "$m" >| "$c/redforge"; } 2>/dev/null
  return 0
}
EOF
}
shell_bat_theme() {  # a color written as #NN000000 is number NN of the terminal's 256
  local k v
  c() { v="${1##*38;5;}"; printf '#%02x000000' "${v%%;*}"; }
  r() { printf '    <dict><key>scope</key><string>%s</string><key>settings</key><dict><key>foreground</key><string>%s</string>%s</dict></dict>\n' "$1" "$(c "$2")" "${3:+<key>fontStyle</key><string>$3</string>}"; }
  cat <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!-- Written by RedForge (./redforge shell). Changes here are overwritten. -->
<plist version="1.0"><dict>
  <key>name</key><string>RedForge</string>
  <key>settings</key><array>
EOF
  printf '    <dict><key>settings</key><dict><key>foreground</key><string>#00000001</string><key>gutterForeground</key><string>%s</string><key>lineHighlight</key><string>%s</string></dict></dict>\n' "$(c "38;5;244")" "$(c "38;5;${RF_C[9]}")"
  r "comment, punctuation.definition.comment" "38;5;244"
  r "string, markup.raw" "${RF_T[str]}"
  r "constant, constant.numeric, constant.language, variable.language" "${RF_T[link]}"
  r "keyword, storage, storage.type, keyword.operator, entity.name.tag" "${RF_T[dir]}" bold
  r "entity.name.function, support.function, variable.function" "${RF_T[exe]}"
  r "entity.name.class, entity.name.type, support.type, support.class, entity.other.attribute-name" "${RF_T[arch]}"
  r "markup.heading, entity.name.section" "${RF_T[dir]}" bold
  r "markup.inserted" "38;5;2"
  r "markup.deleted, invalid" "${RF_T[err]}"
  r "markup.changed" "${RF_T[link]}"
  printf '  </array>\n</dict></plist>\n'
  unset -f c r
}
shell_bat_theme_file() { echo "${XDG_CONFIG_HOME:-$HOME/.config}/bat/themes/RedForge.tmTheme"; }
shell_bat_apply() {  # write bat's theme, or take ours out when the extra is off. shell_bat_apply [remove]
  local f d c; f="$(shell_bat_theme_file)"; d="${f%/*/*}"; c="${XDG_CACHE_HOME:-$HOME/.cache}/bat"
  if shell_toolcolors_on && [ "${1:-}" != remove ]; then
    shell_toolcolors_pick
    mkdir -p "${f%/*}" && shell_bat_theme > "$f" || { warn "Couldn't write bat's colors to $f."; return 0; }
  else
    grep -q "Written by RedForge" "$f" 2>/dev/null || return 0
    rm -f "$f"; rmdir "$d/themes" "$d" 2>/dev/null
    if [ -z "$(find "$d/themes" "$d/syntaxes" -type f 2>/dev/null | head -1)" ]; then   # nothing of yours in the cache
      rm -f "$c/themes.bin" "$c/syntaxes.bin" "$c/metadata.yaml" "$c/redforge"; rmdir "$c" 2>/dev/null; return 0
    fi
  fi
  rm -f "$c/redforge"
  bash -c "$(shell_bat_sync_code)"$'\n'rf_bat_sync
  shell_toolcolors_on && [ "${1:-}" != remove ] || rm -f "$c/redforge"
  return 0
}

# ── examples for the picker and 'shell styles' ──
preview_vpn_down() {  # <style> <theme> — also when the VPN isn't ticked, so you see what ticking it gives
  local PROMPT_SHOW="$PROMPT_SHOW"
  if ! prompt_shows vpn "$1"; then PROMPT_SHOW="$(prompt_shown "$1") vpn"; fi
  prompt_render "$1" "$2" down
}
preview_compact() {  # <style> <theme> — two finished commands, drawn by the real code
  command -v zsh >/dev/null 2>&1 || return 0
  local st="$1" cmd; [ "$st" = starship ] && st=classic   # the short line is the same; its parts come from RF_SHOW below
  cmd="$(prompt_hl_styles "$2" | sed -n 's/^command=//p')"
  TERM=xterm-256color RF_CODE="$(prompt_code "$st" "$2")"$'\n'"RF_SHOW=' $(prompt_shown "$1") '"$'\n'"$(shell_compact_code)" RF_CMD="$(rf_hl_esc "$cmd")" zsh -f -c '
    emulate -L zsh; eval "$RF_CODE"; RF_VFILE=/dev/null; zle() { : }; unset TARGET ENGAGEMENT
    rf_line() { rf_compact; (exit $1); print -P -- "$PROMPT$RF_CMD$2%f%b%u$3"; print -P -- "%F{244}…output…%f"; rf_uncompact }
    RF_DUR=;    rf_line 0 nmap " -sV 10.129.2.5"
    RF_DUR=42s; rf_line 1 ls " loot"' 2>/dev/null
}
preview_toolcolors() {  # <theme>
  local PROMPT_THEME="$1" e=$'\e['; local n="${e}0m"
  shell_toolcolors_pick
  printf '%s\n' "${DIM}ls ${NC} ${e}${RF_T[dir]}mloot${n}/  ${e}${RF_T[exe]}mscan.sh${n}  notes.txt  ${e}${RF_T[arch]}mbackup.zip${n}  ${e}${RF_T[link]}mlatest${n}  ${e}${RF_T[loot]}mid_rsa${n}  ${e}${RF_T[err]};9mbroken-link${n}"
  printf '%s\n' "${DIM}bat${NC} ${e}${RF_T[dir]};1mif${n} ${e}${RF_T[exe]}mping${n} -c1 dc01${e}${RF_T[dir]};1m;${n} ${e}${RF_T[dir]};1mthen${n} ${e}${RF_T[exe]}mecho${n} ${e}${RF_T[str]}m'up'${n}${e}${RF_T[dir]};1m;${n} ${e}${RF_T[dir]};1mfi${n}  ${e}38;5;244m# comment${n}"
  printf '%s\n' "${DIM}fzf${NC} ${e}38;5;${RF_C[0]}m>${n} smb   ${e}48;5;${RF_C[9]};38;5;231m nxc ${e}38;5;${RF_C[4]}msmb${e}38;5;231m 10.129.2.5 ${n}   nmap --script ${e}38;5;${RF_C[4]}msmb${n}-os-discovery"
}
