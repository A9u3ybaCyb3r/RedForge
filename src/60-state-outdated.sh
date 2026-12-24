# ═════════════════════════════════════════════════════════════════
# STATE FILE + OUTDATED CHECK
#
# ~/.config/redforge/installed.tsv records every tool this script has
# installed (or "adopted" — found already present): how it was installed
# (apt/pipx/git/go/file/container), the version or commit it had, and
# when. `outdated` compares that against what upstream/pins offer.
#   key<TAB>method<TAB>ref<TAB>date<TAB>source      (source: installed|adopted)
# Plain TSV on purpose: no jq/python needed to read or repair it.
# ═════════════════════════════════════════════════════════════════
STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/redforge"
STATE_FILE="$STATE_DIR/installed.tsv"
TOOLSET_FILE="$STATE_DIR/toolset.conf"
declare -A ST_METHOD=() ST_REF=() ST_DATE=() ST_SRC=()
ST_LOADED=""

state_load() {
  [ -n "$ST_LOADED" ] && return 0
  ST_LOADED=1; ST_METHOD=(); ST_REF=(); ST_DATE=(); ST_SRC=()
  [ -r "$STATE_FILE" ] || return 0
  local k m r d s
  while IFS=$'\t' read -r k m r d s; do
    case "$k" in ''|'#'*) continue ;; esac
    ST_METHOD[$k]="$m"; ST_REF[$k]="${r:--}"; ST_DATE[$k]="${d:--}"; ST_SRC[$k]="${s:-adopted}"
  done < "$STATE_FILE"
}

state_save() {
  [ "$DRY_RUN" = true ] && return 0
  mkdir -p "$STATE_DIR" 2>/dev/null || return 1
  local tmp k
  tmp="$(mktemp "$STATE_DIR/.installed.XXXXXX")" || return 1
  {
    printf '# %s install state — key<TAB>method<TAB>ref<TAB>date<TAB>source (installed|adopted)\n' "$APP_NAME"
    for k in $(printf '%s\n' "${!ST_METHOD[@]}" | sort); do
      printf '%s\t%s\t%s\t%s\t%s\n' "$k" "${ST_METHOD[$k]}" "${ST_REF[$k]:--}" "${ST_DATE[$k]:--}" "${ST_SRC[$k]:-adopted}"
    done
  } > "$tmp" && mv -f "$tmp" "$STATE_FILE" || { rm -f "$tmp"; return 1; }
}

# pipx data (one `pipx list --json` per run, cleared whenever tools change)
_PIPX_LOADED=""
declare -A _PIPX_VER=() _PIPX_SRC=()
_pipx_norm() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[._-]+/-/g'; }
_pipx_load() {
  [ -n "$_PIPX_LOADED" ] && return 0
  _PIPX_LOADED=1; _PIPX_VER=(); _PIPX_SRC=()
  command -v pipx >/dev/null 2>&1 || return 0
  local json n v s
  json="$(pipx list --json 2>/dev/null)" || true
  [ -n "$json" ] || return 0
  while IFS=$'\t' read -r n v s; do
    [ -n "$n" ] || continue
    n="$(_pipx_norm "$n")"; _PIPX_VER[$n]="$v"; _PIPX_SRC[$n]="${s:--}"
  done < <(printf '%s' "$json" | python3 -I -c '
import sys, json
d = json.load(sys.stdin)
for name, info in (d.get("venvs") or {}).items():
    m = (info.get("metadata") or {}).get("main_package") or {}
    print("%s\t%s\t%s" % (name, m.get("package_version") or "-", m.get("package_or_url") or "-"))
' 2>/dev/null)
}

_pipx_git_commit() {  # venv name → commit pip installed it from (empty if unknown)
  local d f
  d="$(pipx environment --value PIPX_LOCAL_VENVS 2>/dev/null)"; d="${d:-${PIPX_HOME:-$HOME/.local/share/pipx}/venvs}"
  for f in "$d/$1"/lib/python*/site-packages/*.dist-info/direct_url.json; do
    [ -f "$f" ] && [ "$(_pipx_norm "$(basename "${f%-*.dist-info/direct_url.json}")")" = "$1" ] \
      && { grep -oE '"commit_id": *"[0-9a-f]{40}"' "$f" | grep -oE '[0-9a-f]{40}'; return 0; }
  done
  return 0
}

# Binary built by `go install` → "<main package path>\t<module version>\t<module>"
_go_info() {
  command -v go >/dev/null 2>&1 || { printf -- '-\t-\t-\n'; return 0; }
  go version -m "$1" 2>/dev/null | awk -F'\t' '
    $2=="path" { p=$3 }
    $2=="mod" && m=="" { m=$3; v=$4 }
    END { printf "%s\t%s\t%s\n", (p?p:"-"), (v?v:"-"), (m?m:"-") }'
}

# state_probe <key> → "method<TAB>ref<TAB>target" for an installed tool; rc 1 if not installed.
state_probe() {
  local key="$1" line kind target ref
  tool_is_installed "$key" || return 1
  line="$(_uninst_plan "$key" 2>/dev/null | head -1)"
  [ -n "$line" ] || { printf 'unknown\t-\t-\n'; return 0; }
  IFS='|' read -r kind target <<<"$line"
  case "$kind" in
    apt)  ref="$(dpkg-query -W -f='${Version}' "$target" 2>/dev/null)"; printf 'apt\t%s\t%s\n' "${ref:--}" "$target" ;;
    pipx) _pipx_load; printf 'pipx\t%s\t%s\n' "${_PIPX_VER[$(_pipx_norm "$target")]:--}" "$target" ;;
    rm)
      if [ -d "$target/.git" ]; then
        ref="$(git -C "$target" rev-parse HEAD 2>/dev/null)"; printf 'git\t%s\t%s\n' "${ref:--}" "$target"
      elif [[ "$target" == "$GO_BIN/"* ]]; then
        ref="$(_go_info "$target" | cut -f2)"; printf 'go\t%s\t%s\n' "${ref:--}" "$target"
      else printf 'file\t-\t%s\n' "$target"; fi ;;
    compose-down) printf 'container\t-\t%s\n' "$target" ;;
    *) printf 'manual\t-\t-\n' ;;
  esac
}

state_record() {
  local key="$1" out m r
  [ "$DRY_RUN" = true ] && return 0
  [ -n "${TOOL_CHECK[$key]:-}" ] || return 0
  state_load
  if out="$(state_probe "$key")"; then
    IFS=$'\t' read -r m r _ <<<"$out"
    ST_METHOD[$key]="$m"; ST_REF[$key]="${r:--}"; ST_DATE[$key]="$(date +%F)"; ST_SRC[$key]=installed
    state_save
  fi
  return 0
}

state_forget_if_gone() {
  local key="$1"
  state_load
  [ -n "${ST_METHOD[$key]:-}" ] || return 0
  tool_is_installed "$key" && return 0
  unset "ST_METHOD[$key]" "ST_REF[$key]" "ST_DATE[$key]" "ST_SRC[$key]"
  state_save
}

# Adopt tools that are already installed but not in the state file (first
# run, or tools installed by hand) and drop entries for tools that are gone.
state_sync() {
  state_load
  local cat key out m r changed=0
  for cat in "${CATEGORY_KEYS[@]}"; do
    for key in ${CATEGORY_TOOLS[$cat]}; do
      [ -n "${TOOL_CHECK[$key]:-}" ] || continue
      if tool_is_installed "$key"; then
        if [ -z "${ST_METHOD[$key]:-}" ]; then
          out="$(state_probe "$key")" || continue
          IFS=$'\t' read -r m r _ <<<"$out"
          ST_METHOD[$key]="$m"; ST_REF[$key]="${r:--}"; ST_DATE[$key]="$(date +%F)"; ST_SRC[$key]=adopted
          changed=1
        fi
      elif [ -n "${ST_METHOD[$key]:-}" ]; then
        unset "ST_METHOD[$key]" "ST_REF[$key]" "ST_DATE[$key]" "ST_SRC[$key]"; changed=1
      fi
    done
  done
  [ "$changed" = 1 ] && state_save
  return 0
}

cmd_state() {
  case "${1:-list}" in
    path) echo "$STATE_FILE" ;;
    sync) state_sync; state_load; info "State synced — ${#ST_METHOD[@]} tool(s) tracked in $STATE_FILE" ;;
    reset) rm -f "$STATE_FILE"; ST_LOADED=""; info "State file removed — it is rebuilt on the next install/outdated run." ;;
    list|"")
      state_sync; state_load
      [ "${#ST_METHOD[@]}" -gt 0 ] || { warn "Nothing tracked yet."; return 0; }
      echo -e "${BOLD}Tracked tools${NC}  ${DIM}($STATE_FILE)${NC}\n"
      printf "  ${DIM}%-26s %-10s %-22s %-11s %s${NC}\n" TOOL METHOD VERSION/COMMIT DATE SOURCE
      local k
      for k in $(printf '%s\n' "${!ST_METHOD[@]}" | sort); do
        printf "  %-26s %-10s %-22s %-11s %s\n" "${TOOL_NAME[$k]:-$k}" "${ST_METHOD[$k]}" "${ST_REF[$k]:0:20}" "${ST_DATE[$k]}" "${ST_SRC[$k]}"
      done
      echo -e "\n  ${DIM}${#ST_METHOD[@]} tracked · 'installed' = put here by $APP_NAME, 'adopted' = already present when first seen${NC}" ;;
    *) error "Usage: ./${APP_CMD} state [list|sync|path|reset]"; return 1 ;;
  esac
}

# ── outdated ─────────────────────────────────────────────────────
_git_upstream() { timeout 20 git ls-remote "$1" HEAD 2>/dev/null | awk '{print $1; exit}'; }
_pypi_latest() {
  curl -fsS --max-time 8 "https://pypi.org/pypi/$1/json" 2>/dev/null \
    | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["info"]["version"])' 2>/dev/null
}
_go_latest() {
  local esc; esc="$(printf '%s' "$1" | sed -E 's/[A-Z]/!\L&/g')"
  curl -fsS --max-time 8 "https://proxy.golang.org/${esc}/@latest" 2>/dev/null \
    | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["Version"])' 2>/dev/null
}
_ver_gt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]; }

# outdated_check <key> → "status<TAB>method<TAB>installed<TAB>available"
#   status: current | outdated | untracked | unknown
outdated_check() {
  local key="$1" out m r target st="unknown" inst="" avail="" url sha src cand p v mod name
  out="$(state_probe "$key")" || return 1
  IFS=$'\t' read -r m r target <<<"$out"
  pins_load
  case "$m" in
    apt)
      inst="$r"
      cand="$(apt-cache policy "$target" 2>/dev/null | awk '/Candidate:/{print $2; exit}')"
      avail="${cand:--}"
      if [ -z "$cand" ] || [ "$cand" = "(none)" ] || [ "$cand" = "$r" ]; then st=current
      elif dpkg --compare-versions "$cand" gt "$r" 2>/dev/null; then st=outdated
      else st=current; fi ;;
    pipx)
      _pipx_load
      name="$(_pipx_norm "$target")"; src="${_PIPX_SRC[$name]:--}"; inst="$r"
      if [[ "$src" == git+* ]]; then
        url="${src#git+}"; sha=""
        if [[ "$url" =~ ^(.+)@([0-9a-f]{7,40})$ ]]; then url="${BASH_REMATCH[1]}"; sha="${BASH_REMATCH[2]}"; fi
        # custom tools are installed without a commit in the URL — pip records the one it built
        [ -z "$sha" ] && [ -n "${CUSTOM_CMD[$key]:-}" ] && sha="$(_pipx_git_commit "$name")"
        if [ "$PIN_MODE" != latest ] && [ -n "${PIN_GIT[$(_pin_norm "$url")]:-}" ]; then avail="${PIN_GIT[$(_pin_norm "$url")]}"
        else avail="$(_git_upstream "$url")"; fi
        inst="${sha:-unpinned}"
        if [ -z "$avail" ]; then st=unknown
        elif [ -z "$sha" ]; then st=outdated      # installed unpinned — can't prove it matches
        elif [ "$sha" = "$avail" ] || [[ "$avail" == "$sha"* ]]; then st=current
        else st=outdated; fi
      else
        avail="$(_pypi_latest "$name")"
        if [ -z "$avail" ]; then st=unknown
        elif [ "$avail" = "$r" ]; then st=current
        elif _ver_gt "$avail" "$r"; then st=outdated
        else st=current; fi
      fi ;;
    git)
      inst="$r"
      url="$(git -C "$target" remote get-url origin 2>/dev/null)"
      if [ "$PIN_MODE" != latest ] && [ -n "${PIN_GIT[$(_pin_norm "$url")]:-}" ]; then avail="${PIN_GIT[$(_pin_norm "$url")]}"
      else avail="$(_git_upstream "$url")"; fi
      if [ -z "$avail" ] || [ "$inst" = "-" ]; then st=unknown
      elif [ "$inst" = "$avail" ]; then st=current
      else st=outdated; fi ;;
    go)
      IFS=$'\t' read -r p v mod <<<"$(_go_info "$target")"
      inst="$v"
      if [ "$PIN_MODE" != latest ] && [ -n "${PIN_GO[$p]:-}" ]; then avail="${PIN_GO[$p]}"
      elif [ "$mod" != "-" ]; then avail="$(_go_latest "$mod")"; fi
      if [ -z "$avail" ] || [ "$inst" = "-" ]; then st=unknown
      elif [ "$inst" = "$avail" ]; then st=current
      elif _ver_gt "$avail" "$inst"; then st=outdated
      else st=current; fi ;;
    *) st=untracked ;;
  esac
  printf '%s\t%s\t%s\t%s\n' "$st" "$m" "${inst:--}" "${avail:--}"
}

_short_ref() {  # long commit hashes → 8 chars; everything else untouched (max 20)
  local v="$1"
  [[ "$v" =~ ^[0-9a-f]{40}$ ]] && v="${v:0:8}"
  printf '%s' "${v:0:20}"
}

cmd_outdated() {
  local show_all=false targets=() a keys=() k cat n=0 i=0 line st m inst avail
  for a in "$@"; do case "$a" in --all|-a) show_all=true ;; *) targets+=("$a") ;; esac; done
  banner
  state_sync; state_load
  _update_resolve_keys "${targets[@]}" || return 1
  keys=("${UPD_KEYS[@]}")
  [ "${#keys[@]}" -gt 0 ] || { warn "No installed tools to check."; return 0; }

  step "Checking ${#keys[@]} installed tool(s) against upstream — mode: $([ "$PIN_MODE" = latest ] && echo 'latest upstream' || echo 'pinned versions (redforge.pins)')"
  local rows_out=() rows_unk=() rows_cur=() rows_unt=() frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
  for k in "${keys[@]}"; do
    i=$((i + 1))
    [ -t 1 ] && printf "\r${CYAN}%s${NC} [%d/%d] %-32.32s" "${frames:$((i % ${#frames})):1}" "$i" "${#keys[@]}" "${TOOL_NAME[$k]}"
    line="$(outdated_check "$k")" || continue
    IFS=$'\t' read -r st m inst avail <<<"$line"
    line="$(printf '%s\t%s\t%s\t%s\t%s' "$k" "$m" "$(_short_ref "$inst")" "$(_short_ref "$avail")" "$st")"
    case "$st" in outdated) rows_out+=("$line") ;; unknown) rows_unk+=("$line") ;; untracked) rows_unt+=("$line") ;; *) rows_cur+=("$line") ;; esac
  done
  [ -t 1 ] && printf "\r%*s\r" 60 ''

  _orow() {
    local kk mm ii aa ss c sym
    IFS=$'\t' read -r kk mm ii aa ss <<<"$1"
    case "$ss" in outdated) c="$YELLOW"; sym="↑ outdated" ;; unknown) c="$DIM"; sym="? unknown" ;; untracked) c="$DIM"; sym="· not tracked" ;; *) c="$GREEN"; sym="✓ current" ;; esac
    printf "  %-30s %-9s %-22s %-22s ${c}%s${NC}\n" "${TOOL_NAME[$kk]:-$kk}" "$mm" "$ii" "$aa" "$sym"
  }
  if [ $(( ${#rows_out[@]} + ${#rows_unk[@]} )) -gt 0 ] || [ "$show_all" = true ]; then
    printf "\n  ${DIM}%-30s %-9s %-22s %-22s %s${NC}\n" TOOL METHOD INSTALLED AVAILABLE STATUS
    for line in "${rows_out[@]}" "${rows_unk[@]}"; do [ -n "$line" ] && _orow "$line"; done
    if [ "$show_all" = true ]; then for line in "${rows_cur[@]}" "${rows_unt[@]}"; do [ -n "$line" ] && _orow "$line"; done; fi
  fi
  echo ""
  echo -e "  ${YELLOW}↑ ${#rows_out[@]} outdated${NC}   ${GREEN}✓ ${#rows_cur[@]} current${NC}   ${DIM}? ${#rows_unk[@]} couldn't check · ${#rows_unt[@]} not version-tracked (binaries/scripts/containers)${NC}"
  if [ "${#rows_out[@]}" -gt 0 ]; then
    echo -e "  ${DIM}apt tools reflect your last 'apt update' (./${APP_CMD} maintenance update). Git/go tools compare against ${APP_CMD}.pins;"
    echo -e "  run './${APP_CMD} pins update' to move the pins to newest upstream first, or add --latest to compare against upstream HEAD.${NC}"
  fi
  [ "${#rows_unk[@]}" -gt 0 ] && echo -e "  ${DIM}'unknown' usually means offline or the upstream couldn't be reached.${NC}"
  return 0
}

