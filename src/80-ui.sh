# ═════════════════════════════════════════════════════════════════
# INTERACTIVE UI — arrow keys, space to tick, enter to run
# Falls back to the numbered menus when there is no TTY (pipes, cron,
# CI) or when --plain / NO_TUI is set.
# ═════════════════════════════════════════════════════════════════
PLAIN_UI=false
ui_interactive() { [ "$PLAIN_UI" != true ] && [ -z "${NO_TUI:-}" ] && [ -t 0 ] && [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; }

UI_KIND=(); UI_LBL=(); UI_VAL=(); UI_DESC=(); UI_RP=(); UI_RC=(); UI_SEL=(); UI_NOALL=()
UI_N=0; UI_CUR=0; UI_TOP=0; UI_START=""; UI_TITLE=""; UI_HINT=""; UI_MODE=single; UI_KEYS=""; UI_HDRFN=""; UI_LRFN=""
UI_RET=cancel; UI_PICK=-1; UI_ACTIVE=""; KEY=""; TS_COUNT=0; TOOLSET_CUSTOM=false

ui_reset() { UI_KIND=(); UI_LBL=(); UI_VAL=(); UI_DESC=(); UI_RP=(); UI_RC=(); UI_SEL=(); UI_NOALL=(); UI_N=0; UI_TITLE=""; UI_HINT=""; UI_MODE=single; UI_KEYS=""; UI_HDRFN=""; UI_LRFN=""; }
ui_head() { UI_KIND+=(h); UI_LBL+=("$1"); UI_VAL+=(""); UI_DESC+=(""); UI_RP+=(""); UI_RC+=(""); UI_SEL+=(0); UI_NOALL+=(0); UI_N=$((UI_N + 1)); }
# ui_item <label> <value> [description] [right-text] [right-color] [selected 0/1] [exclude-from-select-all 0/1]
ui_item() { UI_KIND+=(i); UI_LBL+=("$1"); UI_VAL+=("$2"); UI_DESC+=("${3:-}"); UI_RP+=("${4:-}"); UI_RC+=("${5:-}"); UI_SEL+=("${6:-0}"); UI_NOALL+=("${7:-0}"); UI_N=$((UI_N + 1)); }

ui_enter() {
  [ -n "$UI_ACTIVE" ] && return 0
  UI_ACTIVE=1; disable_mouse
  printf '\033[?1049h\033[?25l'
}
ui_leave() {
  [ -n "$UI_ACTIVE" ] || return 0
  UI_ACTIVE=""
  printf '\033[?25h\033[?1049l'
}

# Read one key → KEY (up/down/left/right/home/end/pgup/pgdn/enter/space/esc/bs/eof/none or the character)
ui_key() {
  local k r t
  KEY=none
  IFS= read -rsn1 k || { KEY=eof; return 0; }
  if [ "$k" = $'\e' ]; then
    if IFS= read -rsn1 -t 0.05 r; then
      if [ "$r" = "[" ] || [ "$r" = "O" ]; then
        IFS= read -rsn1 -t 0.05 r || r=""
        case "$r" in
          A) KEY=up ;; B) KEY=down ;; C) KEY=right ;; D) KEY=left ;; H) KEY=home ;; F) KEY=end ;;
          [0-9]) IFS= read -rsn1 -t 0.05 t || t=""
                 case "$r" in 5) KEY=pgup ;; 6) KEY=pgdn ;; 1|7) KEY=home ;; 4|8) KEY=end ;; esac ;;
        esac
      fi
    else KEY=esc; fi
  else
    case "$k" in
      '') KEY=enter ;; ' ') KEY=space ;; $'\x7f'|$'\b') KEY=bs ;; $'\x03'|$'\x04') KEY=eof ;; *) KEY="$k" ;;
    esac
  fi
}

# Move the cursor to the next/previous selectable row. ui_step <dir> <wrap 0|1>
ui_step() {
  local dir=$1 wrap=$2 j=$UI_CUR
  while :; do
    j=$((j + dir))
    if [ "$j" -lt 0 ] || [ "$j" -ge "$UI_N" ]; then
      [ "$wrap" = 1 ] || return 1
      j=$(( (j + UI_N) % UI_N ))
    fi
    [ "${UI_KIND[$j]}" = i ] && { UI_CUR=$j; return 0; }
    [ "$j" -eq "$UI_CUR" ] && return 1
  done
}

ui_draw() {
  local W R hdr="" hdr_n=0 rows i end out="" lbl rp box mark lw line desc dl sel=0 pad
  W="$(tput cols 2>/dev/null || echo 80)"; R="$(tput lines 2>/dev/null || echo 24)"
  [ "$W" -gt 110 ] && W=110
  if [ -n "$UI_HDRFN" ]; then hdr="$($UI_HDRFN)"; hdr_n="$(printf '%s\n' "$hdr" | wc -l)"; fi
  rows=$(( R - hdr_n - 8 )); [ "$rows" -lt 4 ] && rows=4
  [ "$UI_N" -lt "$rows" ] && rows=$UI_N
  # keep the cursor inside the viewport (pull its section header into view too)
  [ "$UI_CUR" -lt "$UI_TOP" ] && UI_TOP=$UI_CUR
  [ "$UI_CUR" -ge $((UI_TOP + rows)) ] && UI_TOP=$((UI_CUR - rows + 1))
  while [ "$UI_TOP" -gt 0 ] && [ "$UI_TOP" -eq "$UI_CUR" ] && [ "${UI_KIND[$((UI_TOP - 1))]}" != i ]; do UI_TOP=$((UI_TOP - 1)); done
  [ -n "$hdr" ] && out+="${hdr}"$'\n'
  [ -n "$UI_TITLE" ] && out+="  ${BOLD}${UI_TITLE}${NC}"$'\n'
  out+=$'\n'
  end=$((UI_TOP + rows)); [ "$end" -gt "$UI_N" ] && end=$UI_N
  for ((i = UI_TOP; i < end; i++)); do
    case "${UI_KIND[$i]}" in
      h) out+="  ${CYAN}${BOLD}${UI_LBL[$i]}${NC}"$'\n' ;;
      *)
        box=""
        if [ "$UI_MODE" = multi ]; then [ "${UI_SEL[$i]}" = 1 ] && box="${GREEN}[✔]${NC} " || box="${DIM}[ ]${NC} "; fi
        rp="${UI_RP[$i]}"
        lw=$(( W - 10 - 18 )); [ "$UI_MODE" = multi ] && lw=$((lw - 4)); [ "$lw" -lt 12 ] && lw=12
        lbl="${UI_LBL[$i]:0:$lw}"
        # pad by characters, not bytes (printf %-*s miscounts ·, … and other UTF-8)
        printf -v pad '%*s' $(( lw - ${#lbl} )) ''; lbl+="$pad"
        if [ "$i" -eq "$UI_CUR" ]; then mark="${BRAND}${BOLD}❯${NC} "; lbl="${BRAND}${BOLD}${lbl}${NC}"; else mark="  "; fi
        out+="  ${mark}${box}${lbl} ${UI_RC[$i]}${rp:0:18}${NC}"$'\n' ;;
    esac
  done
  for ((i = end - UI_TOP; i < rows; i++)); do out+=$'\n'; done
  if [ "$UI_N" -gt "$rows" ]; then
    out+="  ${DIM}$(printf '─%.0s' $(seq 1 $((W - 18)))) $((UI_CUR + 1))/${UI_N}${NC}"$'\n'
  else out+="  ${DIM}$(printf '─%.0s' $(seq 1 $((W - 4))))${NC}"$'\n'; fi
  desc="${UI_DESC[$UI_CUR]:-}"
  dl="$(printf '%s' "$desc" | fold -s -w $((W - 6)) | head -2)"
  out+="  ${DIM}$(printf '%s\n' "$dl" | sed -n 1p)${NC}"$'\n'
  out+="  ${DIM}$(printf '%s\n' "$dl" | sed -n 2p)${NC}"$'\n'
  if [ "$UI_MODE" = multi ]; then
    for ((i = 0; i < UI_N; i++)); do [ "${UI_SEL[$i]}" = 1 ] && sel=$((sel + 1)); done
    out+="  ${YELLOW}${sel} selected${NC}  ${DIM}${UI_HINT}${NC}"
  else out+="  ${DIM}${UI_HINT}${NC}"; fi
  printf '\033[H'
  while IFS= read -r line; do printf '%s\033[K\n' "$line"; done <<<"$out"
  printf '\033[J'
}

# Run the menu already built with ui_reset/ui_head/ui_item. Sets UI_RET:
#   enter (UI_PICK = row) · key (an extra key from UI_KEYS was pressed, UI_PICK = row) · cancel · eof
ui_run() {
  local i first=-1 h
  UI_RET=cancel; UI_PICK=-1
  for ((i = 0; i < UI_N; i++)); do [ "${UI_KIND[$i]}" = i ] && { first=$i; break; }; done
  [ "$first" -ge 0 ] || return 1
  UI_CUR=$first; UI_TOP=0
  if [ -n "$UI_START" ] && [ "$UI_START" -lt "$UI_N" ] 2>/dev/null && [ "${UI_KIND[$UI_START]}" = i ]; then UI_CUR=$UI_START; fi
  UI_START=""
  ui_enter
  while :; do
    ui_draw
    ui_key
    case "$KEY" in
      up) ui_step -1 1 ;;
      down) ui_step 1 1 ;;
      pgup) for h in 1 2 3 4 5 6 7 8; do ui_step -1 0 || break; done ;;
      pgdn) for h in 1 2 3 4 5 6 7 8; do ui_step 1 0 || break; done ;;
      home) UI_CUR=$first; UI_TOP=0 ;;
      end) UI_CUR=$first; while ui_step 1 0; do :; done ;;
      enter) UI_RET=enter; UI_PICK=$UI_CUR; break ;;
      eof) UI_RET=eof; break ;;
      esc) UI_RET=cancel; break ;;
      space) if [ "$UI_MODE" = multi ]; then [ "${UI_SEL[$UI_CUR]}" = 1 ] && UI_SEL[$UI_CUR]=0 || UI_SEL[$UI_CUR]=1; ui_step 1 0 || true; fi ;;
      left)  [ -z "$UI_LRFN" ] || "$UI_LRFN" -1 ;;   # a screen where ←→ changes the highlighted row
      right) [ -z "$UI_LRFN" ] || "$UI_LRFN" 1 ;;
      none|bs) ;;
      *)
        # 1) an extra key the caller wants back  2) multi-select helpers  3) vi keys / q
        if [ -n "$UI_KEYS" ] && [[ "$UI_KEYS" == *"$KEY"* ]]; then UI_RET=key; UI_PICK=$UI_CUR; break; fi
        case "$KEY" in
          a|A) [ "$UI_MODE" = multi ] && for ((i = 0; i < UI_N; i++)); do [ "${UI_KIND[$i]}" = i ] && [ "${UI_NOALL[$i]}" != 1 ] && UI_SEL[$i]=1; done ;;
          n|N) [ "$UI_MODE" = multi ] && for ((i = 0; i < UI_N; i++)); do UI_SEL[$i]=0; done ;;
          k) ui_step -1 1 ;;
          j) ui_step 1 1 ;;
          q|Q) UI_RET=cancel; break ;;
        esac ;;
    esac
  done
  ui_leave
  return 0
}

ui_badge() {  # sets RP / RC for a tool key
  case "$(tool_state_code "$1")" in
    installed) RP="✓ installed"; RC="$GREEN" ;;
    missing)   RP="○ not installed"; RC="$DIM" ;;
    na)        RP="n/a"; RC="$DIM" ;;
    *)         RP="action"; RC="$DIM" ;;
  esac
}

ui_header_main() {
  local dr="" d p
  [ "$DRY_RUN" = true ] && dr="  ${YELLOW}● DRY RUN${NC}"
  [ "$ENGINE_DOCKER" = "not installed" ] && d="${RED}✘${NC}" || d="${GREEN}✔${NC}"
  [ "$ENGINE_PODMAN" = "not installed" ] && p="${RED}✘${NC}" || p="${GREEN}✔${NC}"
  if rf_logo_fits && [ "$(tput lines 2>/dev/null || echo 24)" -ge 32 ]; then
    rf_logo
    echo -e "  ${DIM}red team workstation forge${NC}  ${BOLD}v${VERSION}${NC}${dr}"
  else
    echo -e "${BRAND}${BOLD}  ▌ ${APP_NAME^^}${NC}  ${DIM}red team workstation forge${NC}  ${BOLD}v${VERSION}${NC}${dr}"
  fi
  echo -e "  ${DIM}$(distro_check_label) · $(virt_label) · ${NC}$(whoami)${DIM}@${NC}$(hostname)"
  echo -e "  ${DIM}tools${NC} ${SCAN_INST}/${SCAN_TOTAL} ${GREEN}$(progress_bar "$SCAN_INST" "$SCAN_TOTAL" 18)${NC}  ${DIM}docker${NC} ${d}  ${DIM}podman${NC} ${p}  ${DIM}toolset${NC} $(toolset_installed_count)/$(wc -w <<<"$MY_TOOLSET")"
}

# Install a list of tool keys with one summary at the end (normal screen).
ui_install_keys() {
  [ $# -gt 0 ] || return 0
  clear 2>/dev/null || true
  _SUMMARY_ACTIVE=1; summary_reset
  local k
  pending_add "$@"
  for k in "$@"; do install_tool "$k"; done
  print_summary
  _SUMMARY_ACTIVE=""
  SCAN_DIRTY=1
}

# ── category screen: tick several tools, enter installs them ──
category_menu_ui() {
  local cat="$1" keys k i ci picks start=""
  while true; do
    scan_tool_counts
    read -ra keys <<<"${CATEGORY_TOOLS[$cat]}"
    ci=0; for k in "${keys[@]}"; do [ "${TOOL_STATE[$k]:-0}" = 1 ] && ci=$((ci + 1)); done
    ui_reset
    UI_TITLE="${CATEGORY_LABEL[$cat]}  ·  ${ci}/${#keys[@]} installed"
    for k in "${keys[@]}"; do
      ui_badge "$k"
      ui_item "${TOOL_NAME[$k]}" "$k" "${TOOL_DESC[$k]}" "$RP" "$RC" 0 "$([ "${TOOL_STATE[$k]:-0}" = 1 ] && echo 1 || echo 0)"
    done
    UI_MODE=multi; UI_KEYS="u"; UI_START="$start"
    UI_HINT="↑↓ move · space tick · a all missing · n none · enter install · u uninstall · esc back"
    ui_run
    case "$UI_RET" in
      cancel|eof) return ;;
      key)
        start="$UI_PICK"
        clear 2>/dev/null || true
        uninstall_tool "${UI_VAL[$UI_PICK]}"; SCAN_DIRTY=1; pauseenter ;;
      enter)
        start="$UI_PICK"; picks=()
        for ((i = 0; i < UI_N; i++)); do [ "${UI_SEL[$i]}" = 1 ] && picks+=("${UI_VAL[$i]}"); done
        [ "${#picks[@]}" -gt 0 ] || picks=("${UI_VAL[$UI_PICK]}")
        ui_install_keys "${picks[@]}"; pauseenter ;;
    esac
  done
}

# ── my toolset ──
toolset_menu_ui() {
  local n inst start="" src
  while true; do
    scan_tool_counts
    n="$(wc -w <<<"$MY_TOOLSET")"; inst="$(toolset_installed_count)"
    $TOOLSET_CUSTOM && src="saved in ${TOOLSET_FILE/#$HOME/~}" || src="built-in default list (edit it to save your own)"
    ui_reset
    UI_TITLE="My toolset  ·  ${n} tools  ·  ${src}"
    ui_item "Install my toolset" install "Installs the ${n} tools in your toolset (${inst} already installed). This is your baseline for every new machine." "${inst}/${n}" "$GREEN"
    ui_item "Engagement install: toolset + extras" extras "Installs your main toolset FIRST, then lets you tick any extra tools for this engagement. Extras are one-off unless you choose to add them to your toolset." "" ""
    ui_item "Modify my toolset" edit "Tick or untick any tool in the whole catalog and save the list. Used by newvm and 'Install my toolset'." "" ""
    ui_item "Show my toolset" show "List every tool in your toolset with its install status." "" ""
    ui_item "Reset to default" reset "Delete your saved list and go back to the built-in default toolset." "" ""
    ui_item "Back" back "" "" ""
    UI_HINT="↑↓ move · enter select · esc back"; UI_START="$start"
    ui_run
    [ "$UI_RET" = enter ] || return 0
    start="$UI_PICK"
    case "${UI_VAL[$UI_PICK]}" in
      install) clear 2>/dev/null || true; banner; report_begin; sys_my_toolset; run_report; SCAN_DIRTY=1; pauseenter ;;
      extras)  toolset_extras_ui ;;
      edit)    toolset_edit_ui ;;
      show)    clear 2>/dev/null || true; sys_my_toolset_list; pauseenter ;;
      reset)
        clear 2>/dev/null || true
        read -rp "$(echo -e "${CYAN}?${NC} Reset your toolset to the built-in default? [y/N]: ")" c
        [[ "$c" =~ ^[Yy]$ ]] && cmd_my_toolset reset
        pauseenter ;;
      back) return 0 ;;
    esac
  done
}

# Checklist over the whole catalog, grouped by category.
# toolset_checklist <mode: edit|extras> — extras hides tools already in the toolset or installed.
toolset_checklist() {
  local mode="$1" cat k sel n=0 in_set
  ui_reset
  for cat in "${CATEGORY_KEYS[@]}"; do
    local rows=()
    for k in ${CATEGORY_TOOLS[$cat]}; do
      [ -n "${TOOL_CHECK[$k]:-}" ] || continue
      [ "$k" = vm_guest_tools ] && continue
      in_set=0; [[ " $MY_TOOLSET " == *" $k "* ]] && in_set=1
      if [ "$mode" = extras ]; then
        { [ "$in_set" = 1 ] || [ "${TOOL_STATE[$k]:-0}" = 1 ]; } && continue
      fi
      rows+=("$k:$in_set")
    done
    [ "${#rows[@]}" -gt 0 ] || continue
    ui_head "${CATEGORY_LABEL[$cat]}"
    for k in "${rows[@]}"; do
      local kk="${k%%:*}"; sel=0
      [ "$mode" = edit ] && sel="${k##*:}"
      ui_badge "$kk"
      ui_item "${TOOL_NAME[$kk]}" "$kk" "${TOOL_DESC[$kk]}" "$RP" "$RC" "$sel" 0
      n=$((n + 1))
    done
  done
  UI_MODE=multi; TS_COUNT=$n
}

toolset_edit_ui() {
  local i k new=() old added=() removed=() c
  scan_tool_counts
  toolset_checklist edit
  UI_TITLE="Modify my toolset — tick what belongs on every new machine"
  UI_HINT="↑↓ move · space tick · a all · n none · enter save · esc cancel"
  ui_run
  [ "$UI_RET" = enter ] || { info "Toolset unchanged."; return 0; }
  # keep the existing order, then append new picks in catalog order
  for k in $MY_TOOLSET; do
    for ((i = 0; i < UI_N; i++)); do [ "${UI_KIND[$i]}" = i ] && [ "${UI_VAL[$i]}" = "$k" ] && [ "${UI_SEL[$i]}" = 1 ] && new+=("$k"); done
  done
  for ((i = 0; i < UI_N; i++)); do
    [ "${UI_KIND[$i]}" = i ] && [ "${UI_SEL[$i]}" = 1 ] || continue
    k="${UI_VAL[$i]}"; [[ " ${new[*]} " == *" $k "* ]] || { new+=("$k"); added+=("$k"); }
  done
  for k in $MY_TOOLSET; do [[ " ${new[*]} " == *" $k "* ]] || removed+=("$k"); done
  clear 2>/dev/null || true
  save_my_toolset "${new[@]}"
  info "Saved ${#new[@]} tool(s) to ${TOOLSET_FILE/#$HOME/~}  (+${#added[@]} added, −${#removed[@]} removed)"
  local missing=(); for k in "${added[@]}"; do [ "${TOOL_STATE[$k]:-0}" = 1 ] || missing+=("$k"); done
  if [ "${#missing[@]}" -gt 0 ]; then
    read -rp "$(echo -e "${CYAN}?${NC} Install the ${#missing[@]} newly added tool(s) now? [Y/n]: ")" c
    [[ "$c" =~ ^[Nn]$ ]] || ui_install_keys "${missing[@]}"
  fi
  pauseenter
}

# Engagement flow: main toolset first, then a one-off picker for extras.
toolset_extras_ui() {
  local i k picks=() n c
  clear 2>/dev/null || true
  banner
  step "Step 1/2 — installing your main toolset first ($(wc -w <<<"$MY_TOOLSET") tools)"
  report_begin; sys_my_toolset; run_report
  SCAN_DIRTY=1; scan_tool_counts
  toolset_checklist extras; n=$TS_COUNT
  if [ "$n" -eq 0 ]; then info "Everything in the catalog is already installed or in your toolset."; pauseenter; return 0; fi
  echo ""
  step "Step 2/2 — pick any extra tools for this engagement"
  sleep 1
  UI_TITLE="Extra tools for this engagement — ${n} not installed yet"
  UI_HINT="↑↓ move · space tick · a all · n none · enter install ticked · esc skip"
  ui_run
  if [ "$UI_RET" != enter ]; then info "No extras selected."; pauseenter; return 0; fi
  for ((i = 0; i < UI_N; i++)); do [ "${UI_KIND[$i]}" = i ] && [ "${UI_SEL[$i]}" = 1 ] && picks+=("${UI_VAL[$i]}"); done
  [ "${#picks[@]}" -gt 0 ] || { info "No extras selected."; pauseenter; return 0; }
  ui_install_keys "${picks[@]}"
  read -rp "$(echo -e "${CYAN}?${NC} Also add these ${#picks[@]} tool(s) to your saved toolset? [y/N]: ")" c
  if [[ "$c" =~ ^[Yy]$ ]]; then save_my_toolset $MY_TOOLSET "${picks[@]}"; info "Toolset now has $(wc -w <<<"$MY_TOOLSET") tools."; fi
  pauseenter
}

# ── system & maintenance (arrow-key version of the old numbered menu) ──
