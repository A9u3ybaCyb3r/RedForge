#!/usr/bin/env bash
# RedForge test runner.
#
#   ci/run-tests.sh              offline tests (default; safe anywhere, needs no root or network)
#   RF_TEST_NETWORK=1 ci/run-tests.sh   also run the network tests (real git/pipx/PyPI updates in a temp HOME)
#   RF_TEST_TOOLCHAINS=1 (with network)  also really install Nim + Rust in the temp HOME and test-build Linux/Windows binaries
#   ci/run-tests.sh static|cli|ui|network      run one group
#
# Every test runs with HOME, XDG_CONFIG_HOME, GOPATH and GOCACHE pointed at a throw-away
# directory, and everything that could install anything runs with --dry-run, so the host is
# never changed. Exit status is non-zero if any test fails.
set -u
cd "$(dirname "$0")/.." || exit 2
ROOT="$PWD"; RF="$ROOT/redforge"
GROUP="${1:-all}"
PASS=0; FAIL=0; FAILED=()

if [ -t 1 ]; then G=$'\033[32m'; R=$'\033[31m'; Y=$'\033[33m'; N=$'\033[0m'; else G=''; R=''; Y=''; N=''; fi
ok()   { PASS=$((PASS + 1)); echo "${G}ok${N}     - $1"; }
nok()  { FAIL=$((FAIL + 1)); FAILED+=("$1"); echo "${R}NOT OK${N} - $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -"${3:-15}" | sed 's/^/         | /'; return 0; }
skip() { echo "${Y}skip${N}   - $1"; }
section() { echo; echo "── $1 ──"; }

# fresh sandbox per test group; never inherits the caller's HOME/GOPATH
new_home() { cleanup; T="$(mktemp -d /tmp/rf-test-XXXXXX)"; mkdir -p "$T/.config"; }
rf() { env -u CARGO_HOME -u RUSTUP_HOME -u NIMBLE_DIR -u GOBIN HOME="$T" XDG_CONFIG_HOME="$T/.config" GOPATH="$T/go" GOCACHE="$T/.cache/go" GOMODCACHE="$T/go/pkg/mod" \
        NO_TUI=1 bash "$RF" --no-color "$@" </dev/null 2>&1; }
# Go marks its module cache read-only, so make the sandbox writable before deleting it.
cleanup() { local d; for d in "${T:-}" "${T2:-}"; do [ -n "$d" ] && [ -d "$d" ] && { chmod -R u+w "$d" 2>/dev/null; rm -rf "$d"; }; done; }
trap cleanup EXIT

assert_has()  { if grep -qE -- "$2" <<<"$OUT"; then ok "$1"; else nok "$1" "expected /$2/ in:"$'\n'"$OUT"; fi; }
assert_lacks(){ if grep -qE -- "$2" <<<"$OUT"; then nok "$1" "unexpected /$2/ in:"$'\n'"$OUT"; else ok "$1"; fi; }
# a dry-run must never print a shell/runtime error
BAD_PATTERN='command not found|unbound variable|syntax error|bad substitution|bad array subscript|: line [0-9]+:|Traceback'

# ═════════════════════════════════════════════════════════════════
static_tests() {
  section "static checks"
  if bash -n "$RF" 2>/tmp/rf-syntax.$$; then ok "bash -n redforge"; else nok "bash -n redforge" "$(cat /tmp/rf-syntax.$$)"; fi
  rm -f /tmp/rf-syntax.$$
  if [ "$RF" = "$ROOT/redforge" ] && [ -d "$ROOT/src" ]; then
    OUT="$(bash ci/build.sh --check 2>&1)" && ok "redforge is built from the current src/" || nok "redforge is built from the current src/" "$OUT"
  fi
  for f in ci/*.sh; do bash -n "$f" && ok "bash -n $f" || nok "bash -n $f"; done
  if command -v shellcheck >/dev/null 2>&1; then
    OUT="$(shellcheck -f gcc -S warning "$RF" ci/*.sh ci/helpers/*.sh 2>&1)"
    if [ -z "$OUT" ]; then ok "shellcheck: no warnings"; else nok "shellcheck: warnings found" "$OUT" 25; fi
  else skip "shellcheck not installed"; fi
  if command -v python3 >/dev/null 2>&1 && [ -d "$(dirname "$RF")/docs/manual" ]; then
    OUT="$(python3 -I - "$(dirname "$RF")"/docs/manual/*/*.md <<'PYEOF'
import re, subprocess, sys
for f in sys.argv[1:]:
    for m in re.finditer(r"```bash\n(.*?)```", open(f).read(), re.S):
        r = subprocess.run(["bash", "-n"], input=m.group(1), text=True, capture_output=True)
        if r.returncode: print(f, r.stderr.strip())
PYEOF
)"
    [ -z "$OUT" ] && ok "manual guides: every bash block parses" || nok "manual guides: bash syntax errors" "$OUT"
    # the tool reference must cover every tool, with the check the script really uses
    OUT="$(python3 -I - "$(dirname "$RF")" <<'PYEOF'
import re, sys
root = sys.argv[1]; sys.path.insert(0, root + "/ci")
import gen_tool_reference as g
script = open(root + "/redforge").read(); doc = open(root + "/docs/manual/tools/tool-reference.md").read()
check = dict(re.findall(r'^TOOL_CHECK\[([a-z0-9_]+)\]="([^"]*)"', script, re.M))
for k in sorted(set(re.findall(r'^TOOL_NAME\[([a-z0-9_]+)\]=', script, re.M))):
    if f"`{k}` · category" not in doc: print(f"{k}: missing from tool-reference.md"); continue
    c = g.check_cmd(check.get(k, ""), k)
    if c and c not in doc: print(f"{k}: its install check changed — regenerate tool-reference.md")
PYEOF
)"
    [ -z "$OUT" ] && ok "tool reference: every tool, with the script's current install check" || nok "tool reference is out of date (see ci/gen-manual-tools.py)" "$OUT"
    OUT="$(grep -rn -i 'pentestkit' "$(dirname "$RF")"/*.md "$(dirname "$RF")"/docs 2>/dev/null)"
    [ -z "$OUT" ] && ok "docs: no 'pentestkit' left" || nok "docs still mention pentestkit" "$OUT"
  fi
  OUT="$(bash ci/pins-lint.sh 2>&1)"; [ $? -eq 0 ] && ok "pins-lint ($OUT)" || nok "pins-lint" "$OUT"
  OUT="$(python3 -I ci/catalog_check.py 2>&1)"; [ $? -eq 0 ] && ok "$OUT" || nok "catalog consistency" "$OUT" 30
  # the catalog check must be able to fail, or it proves nothing
  local mut; mut="$(mktemp)"; grep -v '^TOOL_DESC\[hydra\]=' "$RF" > "$mut"
  if python3 -I ci/catalog_check.py "$mut" >/dev/null 2>&1; then nok "catalog check detects a deleted TOOL_DESC"; else ok "catalog check detects a deleted TOOL_DESC"; fi
  rm -f "$mut"
}

# ═════════════════════════════════════════════════════════════════
cli_tests() {
  new_home
  section "cli basics"
  OUT="$(rf version)";            assert_has  "version prints name and number" '^RedForge v[0-9]+\.[0-9]+\.[0-9]+$'
  OUT="$(rf help)";               assert_has  "help lists outdated"   '^ +outdated'
  assert_has  "help lists update"        '^ +update '
  assert_has  "help lists my-toolset edit" 'my-toolset edit'
  assert_lacks "help mentions no letter shortcuts for arrow menus" 'letters are shortcuts'
  OUT="$(rf doctor)";             assert_has  "doctor runs"  'Environment check'
  assert_lacks "doctor has no runtime errors" "$BAD_PATTERN"
  OUT="$(rf list)"
  local total; total="$(grep -cE '✓ installed|○ not installed|\(action\)|n/a' <<<"$OUT")"
  local want; want="$(python3 -I - <<'PY'
import re
print(len(set(re.findall(r'^TOOL_NAME\[(\w+)\]=', open('redforge').read(), re.M))))
PY
)"
  [ "$total" = "$want" ] && ok "list shows every catalog tool ($total)" || nok "list shows every catalog tool" "list shows $total, catalog has $want"
  assert_lacks "list has no runtime errors" "$BAD_PATTERN"
  OUT="$(rf search kerberos)";    assert_has  "search finds kerberos tools" 'Kerbrute|Certipy|Rubeus'
  OUT="$(rf search zzzz-no-such-tool)"; assert_has "search with no match says so" 'No tools match'
  OUT="$(rf outdat 2>&1)";        assert_has  "typo suggests the right command" 'Did you mean.*outdated'
  OUT="$(rf install nosuchcat)";  assert_has  "unknown category is rejected" 'Unknown category'
  OUT="$(rf install osint nosuchtool)"; assert_has "an unknown tool is rejected" "Unknown tool"
  OUT="$(rf uninstall nosuchtool)";     assert_has "uninstall of an unknown tool is rejected" 'Unknown tool'
  rf install nosuchcat >/dev/null; [ $? -ne 0 ] && ok "bad input exits non-zero" || nok "bad input exits non-zero"

  section "dry-run: nothing may be installed, nothing may error"
  OUT="$(rf --dry-run newvm)"
  assert_has  "newvm dry-run completes" 'Dry-run summary'
  assert_lacks "newvm dry-run has no runtime errors" "$BAD_PATTERN"
  OUT="$(rf --dry-run my-toolset)"; assert_has "my-toolset dry-run completes" 'Dry-run summary'
  assert_lacks "my-toolset dry-run has no runtime errors" "$BAD_PATTERN"
  local cat cats; cats="$(grep -m1 '^CATEGORY_KEYS=' "$RF" | sed -E 's/.*\((.*)\)/\1/')"
  for cat in $cats; do
    OUT="$(rf --dry-run install "$cat")"
    if grep -qE "$BAD_PATTERN" <<<"$OUT"; then nok "dry-run install $cat" "$(grep -E "$BAD_PATTERN" <<<"$OUT")"
    elif ! grep -q 'Dry-run summary' <<<"$OUT"; then nok "dry-run install $cat (no summary)" "$OUT" 10
    else ok "dry-run install $cat"; fi
  done
  OUT="$(rf --dry-run install-all)"
  assert_has  "install-all dry-run completes" 'Dry-run summary'
  assert_lacks "install-all dry-run has no runtime errors" "$BAD_PATTERN"
  # install targets must be untouched after all those dry-runs (podman/pipx keep their own bookkeeping files; ignore those)
  local leaked=""; for p in .zshrc .bashrc Desktop/Tools go/bin; do [ -e "$T/$p" ] && leaked+="$p "; done
  [ -n "$(find "$T/.local/bin" "$T/.local/share/pipx/venvs" -mindepth 1 2>/dev/null | head -1)" ] && leaked+=".local/bin-or-pipx-venvs-not-empty "
  [ -z "$leaked" ] && ok "dry-run touched no install target (.zshrc, .bashrc, Tools dir, go/bin, ~/.local/bin, pipx venvs)" || nok "dry-run touched an install target" "left behind: $leaked"
  # (the host may or may not have GoPhish; either answer is fine, a crash is not)
  OUT="$(rf --dry-run update phishing)"; assert_has "update <category> runs" 'No installed tools|Everything is up to date|to update'
  assert_lacks "update <category> has no runtime errors" "$BAD_PATTERN"
  OUT="$(rf outdated phishing)";   assert_has "outdated <category> runs" 'No installed tools|outdated'
  assert_lacks "outdated <category> has no runtime errors" "$BAD_PATTERN"

  section "my toolset (saved list)"
  OUT="$(rf my-toolset list)";     assert_has "toolset list shows the default" 'tool\(s\) in your personal toolset'
  local default_n; default_n="$(grep -oE '^[0-9]+ tool' <<<"$OUT" | grep -oE '^[0-9]+')"
  OUT="$(rf my-toolset add kerbrute Hydra bogus-tool)"
  assert_has "add accepts a key and a display name" 'Added Kerbrute'
  assert_has "add accepts a display name (Hydra)" 'Added Hydra|already in your toolset'
  assert_has "add rejects an unknown tool"        'Unknown tool: bogus-tool'
  [ -f "$T/.config/redforge/toolset.conf" ] && ok "toolset.conf is written under XDG_CONFIG_HOME" || nok "toolset.conf is written under XDG_CONFIG_HOME"
  OUT="$(rf my-toolset list)";     assert_has "saved toolset replaces the default" 'kerbrute|Kerbrute'
  OUT="$(rf my-toolset remove kerbrute)"; assert_has "remove works" 'Removed Kerbrute'
  OUT="$(rf my-toolset remove kerbrute)"; assert_has "removing twice is harmless" "isn't in your toolset"
  OUT="$(rf my-toolset reset)";    assert_has "reset returns to the built-in default" 'reset to the built-in default'
  [ ! -f "$T/.config/redforge/toolset.conf" ] && ok "reset deletes toolset.conf" || nok "reset deletes toolset.conf"
  OUT="$(rf my-toolset edit)";     assert_has "edit refuses without a terminal" 'needs an interactive terminal'
  OUT="$(rf my-toolset add)";      assert_has "add with no tool shows usage" 'Usage'
  : "${default_n:=0}"

  section "state file"
  OUT="$(rf state path)";          assert_has "state path is under XDG_CONFIG_HOME" "$T/.config/redforge/installed.tsv"
  OUT="$(rf state sync)";          assert_has "state sync runs" 'State synced'
  local tracked; tracked="$(grep -oE '[0-9]+ tool' <<<"$OUT" | head -1 | grep -oE '^[0-9]+')"
  if [ "${tracked:-0}" -gt 0 ]; then
    [ -f "$T/.config/redforge/installed.tsv" ] && ok "state file is written when tools are tracked ($tracked)" || nok "state file is written when tools are tracked" "$OUT"
    local bad_rows bad_src
    bad_rows="$(grep -v '^#' "$T/.config/redforge/installed.tsv" | awk -F'\t' 'NF!=5{print}' | head -3)"
    [ -z "$bad_rows" ] && ok "every state row has 5 tab-separated fields" || nok "every state row has 5 tab-separated fields" "$bad_rows"
    bad_src="$(grep -v '^#' "$T/.config/redforge/installed.tsv" | awk -F'\t' '$5!="installed" && $5!="adopted"{print}' | head -3)"
    [ -z "$bad_src" ] && ok "state source is installed|adopted" || nok "state source is installed|adopted" "$bad_src"
  else
    [ ! -f "$T/.config/redforge/installed.tsv" ] && ok "state sync on a machine with nothing installed writes no file" || nok "state sync on an empty machine writes no file"
  fi
  # a hand-seeded entry for a tool that is not installed must be dropped by sync, and a seeded one must be listed first
  printf '# test\ngophish\tfile\t-\t2020-01-01\tinstalled\n' > "$T/.config/redforge/installed.tsv"
  if rf list | grep -E "GoPhish" | grep -q "✓ installed"; then skip "seeded-state test (GoPhish is installed on this host)"
  else
    OUT="$(rf state list)";  assert_lacks "state sync drops entries for tools that are no longer installed" 'GoPhish +file'
  fi
  rf state reset >/dev/null; [ ! -f "$T/.config/redforge/installed.tsv" ] && ok "state reset removes the file" || nok "state reset removes the file"
  OUT="$(rf state bogus)";         assert_has "state rejects unknown subcommands" 'Usage'

  section "update safety"
  OUT="$(rf update nosuchtool)";   assert_has "update rejects unknown names" 'Unknown category or tool'
  OUT="$(rf outdated nosuchtool)"; assert_has "outdated rejects unknown names" 'Unknown category or tool'

  section "dev toolchains"
  OUT="$(rf toolchain)";           assert_has "toolchain status lists pipx, Go, Rust, Nim and the shell block" 'pipx.*'$'\n''.*Go.*'$'\n''.*Rust.*'$'\n''.*Nim'
  assert_lacks "toolchain status has no runtime errors" "$BAD_PATTERN"
  OUT="$(rf toolchain help)";      assert_has "toolchain help documents nim windows/linux sets" 'winim' 
  OUT="$(rf toolchain bogus)";     assert_has "toolchain rejects unknown names" 'Unknown toolchain'
  OUT="$(rf --dry-run toolchain all)"
  assert_lacks "dry-run toolchain all has no runtime errors" "$BAD_PATTERN"
  assert_has   "dry-run toolchain all plans rustup from a pinned rustup-init" 'rustup-init \(sha256-pinned'
  assert_has   "dry-run toolchain all plans the pinned Nim build" 'nim-[0-9.]+-linux_.*sha256-pinned'
  assert_has   "dry-run toolchain all plans winim and cligen" 'nimble install -y winim' 
  assert_has   "dry-run toolchain all plans the Linux set" 'nimble install -y cligen'
  OUT="$(rf --dry-run toolchain nim add 'bad;name')"; assert_has "nimble package names are validated" 'Not a valid nimble package name'
  local leaked=""; for p in .zshrc .bashrc .cargo .rustup .local/share/nim .nimble; do [ -e "$T/$p" ] && leaked+="$p "; done
  [ -z "$leaked" ] && ok "dry-run toolchain all touched nothing (rc files, ~/.cargo, ~/.rustup, Nim, nimble)" || nok "dry-run toolchain all touched nothing" "left behind: $leaked"

  section "shell PATH block (real write, sandbox HOME)"
  printf 'alias ll="ls -l"\nexport KEEP_ME=1\n' > "$T/.bashrc"; : > "$T/.zshrc"
  OUT="$(rf toolchain shell)";     assert_has "toolchain shell writes the block" 'PATH block written to ~/.bashrc'
  grep -qxF 'export KEEP_ME=1' "$T/.bashrc" && ok "existing ~/.bashrc lines are kept" || nok "existing ~/.bashrc lines are kept" "$(cat "$T/.bashrc")"
  [ "$(grep -c '^# >>> redforge paths >>>' "$T/.bashrc")" = 1 ] && ok "exactly one block" || nok "exactly one block" "$(cat "$T/.bashrc")"
  ls "$T"/.bashrc.bak.* >/dev/null 2>&1 && ok "a backup is taken before changing ~/.bashrc" || nok "a backup is taken before changing ~/.bashrc"
  local sum1 sum2; sum1="$(md5sum < "$T/.bashrc")"; OUT="$(rf toolchain shell)"; sum2="$(md5sum < "$T/.bashrc")"
  [ "$sum1" = "$sum2" ] && ok "re-running changes nothing (idempotent)" || nok "re-running changes nothing (idempotent)" "$(cat "$T/.bashrc")"
  OUT="$(env -i HOME="$T" PATH=/usr/bin:/bin bash -c 'source "$HOME/.bashrc" && echo "$PATH"' 2>&1)"
  assert_has   "the block puts ~/.local/bin and the go-install dir on PATH in bash" "$T/.local/bin"
  assert_lacks "sourcing the block in bash prints no errors" 'error|not found|unexpected'
  if command -v zsh >/dev/null 2>&1; then
    OUT="$(env -i HOME="$T" PATH=/usr/bin:/bin zsh -c 'source "$HOME/.zshrc" && echo "$PATH"' 2>&1)"
    assert_has   "the block works in zsh" "$T/.local/bin"
    assert_lacks "sourcing the block in zsh prints no errors" 'error|not found|unexpected|parse'
  else skip "zsh not installed"; fi

  section "shell prompt styles"
  OUT="$(rf shell styles)"
  assert_lacks "shell styles has no runtime errors" "$BAD_PATTERN"
  assert_has   "shell styles renders the classic frame" '┌──\(.*💀'
  assert_has   "shell styles renders the HUD with VPN IP and target" 'vpn 10\.10\.14\.7.*target 10\.129\.2\.5'
  assert_has   "shell styles renders Report without user, host or folder" '\[[0-9:]{8}\].*target 10\.129\.2\.5.*[$#].*sudo'
  assert_has   "shell styles shows a VPN drop" '✘ vpn down'
  assert_has   "shell styles shows compact history" '[0-9:]{8} [❯#] nmap -sV'
  assert_has   "shell styles shows the matching colors" 'loot/ +scan\.sh +notes\.txt +backup\.zip'
  assert_has   "shell styles lists the color themes" 'matrix +Green on black'
  # red is reserved for errors while typing: no theme may color commands, flags or separators red
  local hl_red
  hl_red="$(bash -c "source <(sed -n '/^declare -A PROMPT_THEME_COLORS/,/^)/p' '$RF'); source <(sed -n '/^prompt_hl_styles() {/,/^}/p' '$RF')
    for t in \${!PROMPT_THEME_COLORS[@]}; do prompt_hl_styles \$t | grep -E '^(command|alias|builtin|precommand|single-hyphen-option|double-hyphen-option|commandseparator)=' \
      | grep -E 'fg=(red|196|160|124|88|9)(,|\$)' | sed \"s/^/\$t: /\"; done" 2>&1)"
  [ -z "$hl_red" ] && ok "no theme types commands, flags or separators in red (red = error)" || nok "typing colors use red outside errors" "$hl_red"
  OUT="$(rf shell --style bogus)"; assert_has "shell rejects an unknown style" 'Unknown style'
  OUT="$(rf shell --theme bogus)"; assert_has "shell rejects an unknown theme" 'Unknown theme'
  OUT="$(rf shell --show target,bogus)"; assert_has "shell rejects an unknown part" "Unknown part 'bogus'"
  OUT="$(rf shell --extras bogus)"; assert_has "shell rejects an unknown extra" 'Unknown extra'

  section "custom tools (add-tool)"
  while read -r l; do case "$l" in PASS*) ok "add-tool: ${l#PASS }" ;; FAIL*) nok "add-tool: ${l#FAIL }" ;; esac
  done < <(bash ci/helpers/custom-detect.sh "$RF" 2>&1)
  # shellcheck disable=SC2088   # the literal ~ is what a user would pass; redforge expands it
  local hbin='~/.local/bin/rfhello'
  local cf="$T/.config/redforge/custom-tools.conf" hello='mkdir -p ~/.local/bin && printf "#!/bin/sh\necho hi\n" > ~/.local/bin/rfhello && chmod +x ~/.local/bin/rfhello'
  # a sudo that never asks, so real (non-dry-run) installs below can't prompt or touch the system
  mkdir -p "$T/sbin"; printf '#!/bin/sh\n[ "$1" = fuser ] && exit 1   # no apt lock held\nexit 0\n' > "$T/sbin/sudo"; chmod +x "$T/sbin/sudo"
  rfs() { PATH="$T/sbin:$PATH" rf "$@"; }
  OUT="$(rf add-tool)"; assert_has "add-tool without a terminal shows the one-line form" 'Usage: .*add-tool'
  OUT="$(rf add-tool --name Gobuster --cmd 'sudo apt install -y gobuster' --category recon --yes)"
  assert_has "add-tool: a built-in tool (gobuster) is recognised, not duplicated" 'already has this tool: Gobuster'
  OUT="$(rf add-tool --name 'My brute' --cmd 'sudo apt install -y gobuster' --category recon --yes)"
  assert_has "add-tool: the same package under another name is recognised too" 'already has this tool: Gobuster'
  [ ! -e "$cf" ] && ok "add-tool: refusals write nothing" || nok "add-tool: refusals write nothing" "$(cat "$cf")"
  OUT="$(rf --dry-run add-tool --name 'RF Hello' --cmd "$hello" --check "$hbin" --category web)"
  assert_has "add-tool --dry-run says what it would save" 'would save \[rf_hello\]'
  [ ! -e "$cf" ] && ok "add-tool --dry-run writes nothing" || nok "add-tool --dry-run writes nothing"
  OUT="$(rf add-tool --name 'RF Hello' --cmd "$hello" --check "$hbin" --category web)"; assert_has "add-tool without --yes on a non-terminal refuses" 're-run with --yes'
  OUT="$(rf add-tool --name X1 --cmd 'echo "oops' --category web --yes)"; assert_has "add-tool rejects a broken command" "isn't valid shell"
  OUT="$(rf add-tool --name X1 --cmd 'make install' --category web --yes)"; assert_has "add-tool asks for --check when it can't tell" 'add --check'
  OUT="$(rf add-tool --name X1 --cmd 'pipx install x1' --category nope --yes)"; assert_has "add-tool rejects an unknown category" 'Unknown category'
  OUT="$(rf add-tool --name X1 --cmd 'curl -fsSL https://x.invalid/i.sh | bash' --check x1 --category web --dry-run)"; assert_has "add-tool warns about curl | bash" 'straight from the internet'
  OUT="$(rfs add-tool --name 'RF Hello' --cmd "$hello" --check "$hbin" --category web --desc 'Says hi' --yes)"
  assert_has "add-tool saves the tool" "RF Hello saved to .*Web & File Transfer"
  [ "$(stat -c %a "$cf")" = 600 ] && ok "custom-tools.conf is private (600)" || nok "custom-tools.conf mode" "$(ls -l "$cf")"
  OUT="$(rf list)";                 assert_has "custom tool is listed in its category, marked custom" 'RF Hello .*not installed.*\[custom\] Says hi'
  OUT="$(rf --dry-run install web)"; assert_has "category install includes it" '\[dry-run\] Installing RF Hello \(custom\)'
  OUT="$(rf --strict install web rf_hello)"; assert_has "--strict refuses a custom command it can't verify" 'refused by --strict'
  OUT="$(rfs install web rf_hello)"; [ "$("$T/.local/bin/rfhello" 2>/dev/null)" = hi ] && ok "a custom tool really installs" || nok "a custom tool really installs" "$OUT"
  OUT="$(rf install web rf_hello)"; assert_has "second install skips it" 'already installed'
  grep -q '^rf_hello' "$T/.config/redforge/installed.tsv" && ok "install state records it" || nok "install state records it"
  OUT="$(rf my-toolset add rf_hello)"; assert_has "it can join my-toolset" 'Added RF Hello'
  OUT="$(rf my-toolset list)";      assert_has "my-toolset keeps it across runs" 'RF Hello'
  OUT="$(rfs --yes uninstall rf_hello)"; [ ! -e "$T/.local/bin/rfhello" ] && ok "uninstall removes it" || nok "uninstall removes it" "$OUT"
  OUT="$(rfs add-tool --name BadCheck --cmd 'true' --check nosuchcmd9 --category web --yes --install)"; assert_has "a wrong check is reported after install" "doesn't find it"
  OUT="$(rfs add-tool --name Fails --cmd 'echo boom; false' --check nosuchcmd8 --category web --yes --install)"; assert_has "a failing command shows its output" 'boom'
  # hand-edited file: comments and broken blocks survive, and never stop the script
  printf '\n# my note\n[empty]\n[broken]\nname = Broken\ncategory = nope\ncheck = cmd:x\ninstall = x\n[netexec]\ncategory = ad\ncheck = cmd:zz\ninstall = touch %s/pwned\n[evil;id]\ncategory = web\ncheck = cmd:x$(touch %s/pwned)\ninstall = x\n' "$T" "$T" >> "$cf"
  OUT="$(rf custom list)"
  assert_has "a broken block is reported" "\[broken\] unknown category"
  assert_lacks "broken blocks cause no script errors" "$BAD_PATTERN"
  assert_has "a built-in tool can't be overridden from the file" '\[netexec\] RedForge has this tool built in'
  assert_has "the good tools still load" 'RF Hello'
  [ ! -e "$T/pwned" ] && ok "loading the file runs nothing in it" || nok "loading the file ran a command"
  OUT="$(rf custom remove badcheck)"; assert_has "custom remove works" 'BadCheck removed'
  grep -q '# my note' "$cf" && grep -q '^\[broken\]' "$cf" && ! grep -q '^\[badcheck\]' "$cf" && ok "remove touches only its own block" || nok "remove touches only its own block" "$(cat "$cf")"
  OUT="$(rf custom remove rf_hello)"; ! grep -q rf_hello "$T/.config/redforge/toolset.conf" && ok "remove also takes it out of my-toolset" || nok "remove also takes it out of my-toolset"
  OUT="$(rf custom remove netexec)"; assert_has "custom remove refuses a built-in tool" "isn't one of your custom tools"
  chmod 666 "$cf"; OUT="$(rf custom list)"; assert_has "a world-writable file is ignored" 'file ignored'
  rm -f "$cf" "$cf.bak"; rf my-toolset reset >/dev/null

  section "fix history (corrupt ~/.zsh_history)"
  local h="$T/.zsh_history"
  OUT="$(rf fix history)"; assert_has "fix history without a history file is fine" 'nothing to fix'
  printf ': 1:0;first\n\0\0\0: 2:0;sudo ./x.sh\n\0\0\n: 3:0;echo caf\303\251 \\\n  second line\n: 4:0;mid\0dle\n: 5:0;last\n' > "$h"; cp "$h" "$T/hist.orig"
  printf ': 1:0;first\n: 2:0;sudo ./x.sh\n: 3:0;echo caf\303\251 \\\n  second line\n: 4:0;middle\n: 5:0;last\n' > "$T/hist.want"
  OUT="$(rf fix history --check)"; assert_has "fix history --check reports the corruption" 'corrupt: 6 NUL'
  OUT="$(rf doctor)"; assert_has "doctor reports it and names the fix" 'zsh history .*corrupt .*fix history'
  OUT="$(rf --dry-run fix history)"; assert_has "dry-run says what it would do" 'would back up'
  cmp -s "$h" "$T/hist.orig" && [ "$(ls -d "$h"* | wc -l)" = 1 ] && ok "check, doctor and dry-run change nothing" || nok "check, doctor and dry-run change nothing"
  OUT="$(rf fix history)"
  cmp -s "$h" "$T/hist.want" && ok "fix history keeps every command (also multi-line and accented)" || nok "fix history result" "$OUT"$'\n'"$(cat -A "$h")"
  cmp -s "$h".corrupt-backup-* "$T/hist.orig" && [ "$(stat -c %a "$h" "$h".corrupt-backup-* | sort -u)" = 600 ] && ok "the original is backed up; both files are private" || nok "history backup" "$(ls -la "$T")"
  assert_lacks "fix history has no runtime errors" "$BAD_PATTERN"
  OUT="$(rf fix history)"; assert_has "a second run finds it healthy" 'is healthy'
  [ "$(ls -d "$h"* | wc -l)" = 2 ] && ok "no temporary files are left behind" || nok "no temporary files are left behind" "$(ls -a "$T")"
  OUT="$(rf fix history --reset)"; [ -s "$h" ] && ok "--reset without --yes on a non-terminal refuses" || nok "--reset without --yes" "$OUT"
  OUT="$(rf --yes fix history --reset)"; [ -e "$h" ] && [ ! -s "$h" ] && ok "--reset starts empty" || nok "--reset starts empty" "$OUT"
  rm -f "$h"* "$T"/hist.*

  section "tool names, speed, safety"
  OUT="$(rf --dry-run install gobuster)";   assert_has "install takes just a tool name" 'Checking Gobuster'
  OUT="$(rf --dry-run install CERTIPY-ad rustscan)"
  assert_has "install takes a package name in any case" 'Checking Certipy'; assert_has "install takes several tools" 'Checking RustScan'
  OUT="$(rf --dry-run install gobuster nosuchtool)"; assert_lacks "one wrong name: nothing is installed" 'Checking'
  OUT="$(rf --dry-run install blood)";   assert_has "part of a name lists the candidates" 'BloodyAD.*\(bloodyad, in ad\)'
  assert_lacks "part of a name installs nothing" 'Checking'
  OUT="$(rf --dry-run install ad gobuster)"; assert_has "wrong category says where the tool is" "it's in 'recon'"
  OUT="$(rf --dry-run uninstall 'RustScan')"; assert_has "uninstall takes the name shown in the menu" 'RustScan'; assert_lacks "uninstall by name is not 'unknown'" 'Unknown'
  # count the slow calls instead of timing them
  local e; mkdir -p "$T/cnt"
  for e in podman docker pipx; do printf '#!/bin/sh\necho "%s $*" >> "%s/cnt/log"\ncase "$1" in *version) echo "%s version 9.9";; list) echo "netexec 1.0";; esac\n' "$e" "$T" "$e" > "$T/cnt/$e"; chmod +x "$T/cnt/$e"; done
  PATH="$T/cnt:$PATH" rf --version >/dev/null; ! grep -q ' info' "$T/cnt/log" && ok "startup doesn't run docker/podman info" || nok "startup doesn't run docker/podman info" "$(cat "$T/cnt/log")"
  : > "$T/cnt/log"; OUT="$(PATH="$T/cnt:$PATH" rf list)"; [ "$(grep -c '^pipx list' "$T/cnt/log")" = 1 ] && ok "list asks pipx once" || nok "list asks pipx once" "$(cat "$T/cnt/log")"
  assert_has "list still sees pipx tools" 'NetExec .*installed'
  OUT="$(PATH="$T/cnt:$PATH" rf doctor)"; assert_has "doctor still shows the engine status" 'Podman .*9\.9 \(ready\)'
  rm -rf "$T/cnt"
  while read -r l; do case "$l" in PASS*) ok "${l#PASS }" ;; FAIL*) nok "${l#FAIL }" ;; esac
  done < <(bash ci/helpers/safety.sh "$RF" 2>&1)

  section "retry-failed, export/import, self-update"
  while read -r l; do case "$l" in PASS*) ok "${l#PASS }" ;; FAIL*) nok "${l#FAIL }" ;; esac
  done < <(bash ci/helpers/move-retry-update.sh "$RF" 2>&1)

  section "identity: leftover /home/<old> paths"
  OUT="$(rf --dry-run identity fix-paths 'Bad User')"; assert_has "fix-paths rejects an invalid username" "isn't a valid username"
  OUT="$(rf --dry-run identity fix-paths "$(whoami)")"; assert_has "fix-paths refuses old = new" 'both'
  OUT="$(rf --dry-run identity fix-paths nosuchuser9)"; assert_has "fix-paths with nothing to fix says so" 'Nothing in your settings points at /home/nosuchuser9'
  while read -r l; do case "$l" in PASS*) ok "fix-paths: ${l#PASS }" ;; FAIL*) nok "fix-paths: ${l#FAIL }" ;; esac
  done < <(bash ci/helpers/fix-old-paths.sh "$RF" 2>&1)

  section "terminal background (QTerminal)"
  OUT="$(rf --dry-run terminal --transparency 300)"; assert_has "terminal rejects a transparency over 100" 'takes 0-100'
  OUT="$(rf --dry-run terminal bogus)";              assert_has "terminal rejects an unknown background" 'Usage: .*terminal'
  if command -v qterminal >/dev/null 2>&1; then
    OUT="$(rf --dry-run terminal)"
    assert_lacks "terminal dry-run has no runtime errors" "$BAD_PATTERN"
    assert_has   "terminal defaults to the shell theme's tint" 'would install the RedForge-Kali-Red QTerminal scheme'
    assert_has   "terminal dry-run would switch QTerminal (solid by default)" 'colorScheme=RedForge-Kali-Red, TerminalTransparency=0'
    OUT="$(rf --dry-run terminal blood --transparency 20)"; assert_has "terminal <theme> --transparency 20" 'colorScheme=RedForge-Blood, TerminalTransparency=20'
    OUT="$(rf --dry-run terminal black)"; assert_has "terminal black" 'RedForge-Black'
    [ ! -e "$T/.config/qterminal.org/qterminal.ini" ] && ok "terminal dry-run created no qterminal.ini" || nok "terminal dry-run wrote qterminal.ini"
    OUT="$(rf --dry-run shell --theme ghost --style classic)"; assert_has "shell points to the terminal background option" 'Terminal background: match it'
  else
    OUT="$(rf --dry-run terminal)"; assert_has "terminal without QTerminal says so" "QTerminal isn't installed"
  fi
  while read -r l; do case "$l" in PASS*) ok "terminal ini: ${l#PASS }" ;; FAIL*) nok "terminal ini: ${l#FAIL }" ;; esac
  done < <(bash ci/helpers/terminal-ini.sh "$RF" 2>&1)

  section "wallpaper + login background"
  OUT="$(rf --dry-run wallpaper)"
  assert_lacks "wallpaper dry-run has no runtime errors" "$BAD_PATTERN"
  assert_has   "wallpaper defaults to the image shipped in assets/wallpapers" 'Image +Sith-Darkside-Hacker\.png'
  assert_has   "wallpaper dry-run would install the image system-wide" 'would copy Sith-Darkside-Hacker\.png to /usr/share/backgrounds/redforge/'
  [ ! -e "$T/.config/redforge/wallpaper.prev" ] && ok "wallpaper dry-run saved no previous-wallpaper file" || nok "wallpaper dry-run wrote state"
  OUT="$(rf wallpaper /etc/passwd)";  assert_has "wallpaper rejects a file that isn't an image" "isn't a readable"
  OUT="$(rf wallpaper --bogus)";      assert_has "wallpaper rejects an unknown option" 'Usage: .*wallpaper'
  OUT="$(rf --dry-run wallpaper restore)"
  if ls /etc/lightdm/*greeter.conf.redforge.bak >/dev/null 2>&1; then   # this machine has a wallpaper applied
    assert_has "wallpaper restore (dry-run) would put the login config back" 'Restoring .*greeter.conf'
  else
    assert_has "wallpaper restore with nothing changed says so" 'Nothing to restore'
  fi
  OUT="$(rf --dry-run wallpaper --desktop-only)"
  assert_has "wallpaper --desktop-only sets the desktop" '━━ Desktop wallpaper ━'
  assert_lacks "wallpaper --desktop-only leaves the login screen alone" 'greeter.conf and set'
  OUT="$(rf --dry-run wallpaper --login-only)"
  assert_has "wallpaper --login-only titles the login + lock screen" 'Login \+ lock screen background'
  assert_lacks "wallpaper --login-only leaves the desktop alone" 'XFCE backdrop|gsettings|plasma-apply'
  OUT="$(rf --dry-run wallpaper restore --login-only)"; assert_has "wallpaper restore --login-only restores only the login screen" 'Restore login \+ lock screen'
  OUT="$(rf --dry-run wallpaper restore --desktop-only)"; assert_has "wallpaper restore --desktop-only restores only the desktop" 'Restore desktop wallpaper'
  assert_lacks "wallpaper restore --desktop-only leaves the greeter config alone" 'Restoring .*greeter'
  OUT="$(rf --dry-run newvm)"; assert_has "newvm dry-run includes the wallpaper step" 'Wallpaper \+ login background'
  if command -v script >/dev/null 2>&1; then
    local nvq; nvq="$(dirname "$RF")/ci/helpers/newvm-wallpaper-question.sh"
    OUT="$(printf 'y\n\ny\n' | script -qec "bash '$nvq' '$RF'" /dev/null 2>&1 | tr -d '\r')"
    assert_has   "newvm asks about the wallpaper up front" 'Also set the RedForge wallpaper .* \[Y/n\]'
    assert_has   "newvm: yes → the wallpaper step runs after the installs" 'STEP wallpaper .*Sith-Darkside-Hacker\.png'
    assert_has   "newvm: a failed wallpaper step doesn't stop the setup" 'Wallpaper step didn.t finish'
    assert_has   "newvm: setup still completes after it" 'New VM Setup complete'
    OUT="$(printf 'y\nn\ny\n' | script -qec "bash '$nvq' '$RF'" /dev/null 2>&1 | tr -d '\r')"
    assert_lacks "newvm: no → the wallpaper step is skipped" 'STEP wallpaper'
    assert_has   "newvm: no → says how to set it later and continues" 'Wallpaper skipped'
    assert_has   "newvm: no → the rest still runs" 'STEP fix-missing'
  else skip "script (util-linux) not installed"; fi
  rm -f "$T/.zshrc"
  OUT="$(rf --dry-run shell --style hud --theme blue-team --extras none)"
  assert_has "dry-run shell describes the chosen style" "would write prompt style 'hud' in theme 'blue-team'"
  [ ! -e "$T/.zshrc" ] && [ ! -e "$T/.config/redforge/shell.conf" ] && ok "dry-run shell writes nothing" || nok "dry-run shell writes nothing" "$(ls -a "$T" "$T/.config/redforge" 2>&1)"
  if command -v zsh >/dev/null 2>&1 && command -v fzf >/dev/null 2>&1 && dpkg -s zsh-autosuggestions zsh-syntax-highlighting >/dev/null 2>&1; then
    printf 'alias keepme=true\n# pimpmypentest-exegol-prompt-start\nPROMPT=old\n# pimpmypentest-exegol-prompt-end\n' > "$T/.zshrc"
    OUT="$(rf shell --style exegol --theme red-team --extras helpers)"
    assert_lacks "shell (real write) has no runtime errors" "$BAD_PATTERN"
    assert_has   "shell replaces blocks from the older script name" 'older version of this script'
    [ "$(grep -c '^# redforge-prompt-start' "$T/.zshrc")" = 1 ] && ! grep -q pimpmypentest "$T/.zshrc" && grep -qx 'alias keepme=true' "$T/.zshrc" \
      && ok "one prompt block, legacy block gone, other lines kept" || nok "one prompt block, legacy block gone, other lines kept" "$(cat "$T/.zshrc")"
    grep -qx 'STYLE="exegol"' "$T/.config/redforge/shell.conf" && ok "choice saved to shell.conf" || nok "choice saved to shell.conf" "$(cat "$T/.config/redforge/shell.conf" 2>&1)"
    OUT="$(env -i HOME="$T" TERM=xterm-256color PATH=/usr/bin:/bin zsh -c 'source "$HOME/.zshrc"; print -P -- "$PROMPT"; whence -w settarget serve listen' 2>&1)"
    assert_has   "the Exegol prompt renders with a timestamp in zsh" '\[[A-Z][a-z]{2} [0-9]{2}, [0-9]{4} - [0-9:]{8}'
    assert_has   "the helpers extra defines serve/listen/settarget" 'serve: function'
    OUT="$(rf shell --style minimal)"
    [ "$(grep -c '^# redforge-prompt-start' "$T/.zshrc")" = 1 ] && grep -q '^# style: minimal' "$T/.zshrc" && ok "switching style replaces the block (still one)" || nok "switching style replaces the block" "$(cat "$T/.zshrc")"
    ls "$T"/.zshrc.bak.* >/dev/null 2>&1 && ok "a ~/.zshrc backup is taken" || nok "a ~/.zshrc backup is taken"
  else skip "shell real write (zsh, fzf or zsh plugins not installed)"; fi

  section "system upgrade (preview only)"
  OUT="$(rf upgrade --help)";      assert_has "upgrade --help explains --check" '\-\-check'
  OUT="$(rf upgrade --bogus)";     assert_has "upgrade rejects unknown options" 'Unknown option'
  OUT="$(rf upgrade --check --no-refresh)"
  assert_lacks "upgrade --check has no runtime errors" "$BAD_PATTERN"
  assert_has   "upgrade --check shows preflight and plan" 'Preflight'
  assert_has   "upgrade --check reports a plan or up to date" 'Plan|up to date'
  assert_has   "upgrade --check never applies anything" 'Preview only|up to date'
  OUT="$(rf upgrade --no-refresh)"
  if grep -q 'up to date' <<<"$OUT"; then skip "upgrade refusal (nothing to upgrade on this host)"
  else assert_has "upgrade without --yes on a non-terminal refuses" 'Not a terminal'; fi
  OUT="$(rf --dry-run upgrade --no-refresh)"
  assert_lacks "dry-run upgrade has no runtime errors" "$BAD_PATTERN"
}

# ═════════════════════════════════════════════════════════════════
ui_tests() {
  section "arrow-key UI (real pty, --dry-run)"
  if ! python3 -c 'import pty, termios' 2>/dev/null; then skip "pty not available"; return; fi
  if ! command -v tput >/dev/null 2>&1; then skip "tput (ncurses-bin) not installed"; return; fi
  OUT="$(python3 -I ci/ui_tests.py "$RF" 2>&1)"; local rc=$?
  local n_ok n_bad; n_ok="$(grep -c '^ok ' <<<"$OUT")"; n_bad="$(grep -c '^NOT OK' <<<"$OUT")"
  PASS=$((PASS + n_ok)); FAIL=$((FAIL + n_bad))
  if [ "$rc" -eq 0 ]; then echo "${G}ok${N}     - ui_tests: $n_ok checks passed"
  else FAILED+=("ui_tests"); echo "${R}NOT OK${N} - ui_tests: $n_bad failed"; grep -E '^NOT OK' -A8 <<<"$OUT" | sed 's/^/         | /' | head -60; fi
}

# ═════════════════════════════════════════════════════════════════
# Network tests: real downloads/installs, but only inside a temp HOME. No sudo is used
# (apt tools are never selected). Mirrors the manual update tests: an old git clone, an old
# pipx package, and (optionally, slow) an old Go build must each be brought to the pinned/latest version.
network_tests() {
  section "network: real updates inside a temporary HOME"
  command -v git >/dev/null || { skip "git missing"; return; }
  new_home; mkdir -p "$T/Desktop/Tools"
  local pin; pin="$(awk '$1=="git" && $2 ~ /dirkjanm\/krbrelayx/ {print $3}' redforge.pins)"
  if git clone -q --filter=blob:none https://github.com/dirkjanm/krbrelayx "$T/Desktop/Tools/krbrelayx" 2>/dev/null; then
    git -C "$T/Desktop/Tools/krbrelayx" checkout -q --detach "$pin"~2 2>/dev/null
    OUT="$(rf outdated krbrelayx)";   assert_has "git: a clone behind the pin is reported outdated" 'krbrelayx +git .*outdated'
    OUT="$(rf update krbrelayx)";     assert_has "git: update without --yes in a non-tty refuses" 'Not a terminal'
    [ "$(git -C "$T/Desktop/Tools/krbrelayx" rev-parse HEAD)" != "$pin" ] && ok "git: refusal changed nothing" || nok "git: refusal changed nothing"
    OUT="$(rf --yes update krbrelayx)"; assert_has "git: update --yes succeeds" 'Updated: 1'
    [ "$(git -C "$T/Desktop/Tools/krbrelayx" rev-parse HEAD)" = "$pin" ] && ok "git: checked out exactly the pinned commit" || nok "git: checked out exactly the pinned commit"
    OUT="$(rf outdated --all krbrelayx)"; assert_has "git: re-check reports current" 'krbrelayx +git .*current'
    echo "local edit" >> "$T/Desktop/Tools/krbrelayx/README.md"; git -C "$T/Desktop/Tools/krbrelayx" checkout -q --detach "$pin"~1 2>/dev/null
    OUT="$(rf --yes update krbrelayx)";  assert_has "git: a clone with local changes is left alone" 'local changes'
  else skip "git: could not reach github.com"; fi

  if command -v pipx >/dev/null 2>&1 && env HOME="$T" PIPX_HOME="$T/.local/pipx" PIPX_BIN_DIR="$T/.local/bin" pipx install -q holehe==1.60 >/dev/null 2>&1; then
    OUT="$(env PIPX_HOME="$T/.local/pipx" PIPX_BIN_DIR="$T/.local/bin" HOME="$T" XDG_CONFIG_HOME="$T/.config" NO_TUI=1 bash "$RF" --no-color outdated holehe </dev/null 2>&1)"
    assert_has "pipx: an old PyPI package is reported outdated" 'Holehe +pipx .*1\.60.*outdated'
    OUT="$(env PIPX_HOME="$T/.local/pipx" PIPX_BIN_DIR="$T/.local/bin" HOME="$T" XDG_CONFIG_HOME="$T/.config" NO_TUI=1 bash "$RF" --no-color --yes update holehe </dev/null 2>&1)"
    assert_has "pipx: update --yes succeeds" 'Updated: 1'
  else skip "pipx: could not install the old test package"; fi

  if [ -n "${RF_TEST_GO:-}" ] && command -v go >/dev/null 2>&1; then
    env HOME="$T" GOPATH="$T/go" GOCACHE="$T/.cache/go" GOMODCACHE="$T/go/pkg/mod" go install github.com/rverton/webanalyze/cmd/webanalyze@v0.4.5 >/dev/null 2>&1
    OUT="$(rf outdated webanalyze)"; assert_has "go: an old build is reported outdated" 'webanalyze +go .*outdated'
    OUT="$(rf --yes update webanalyze)"; assert_has "go: update --yes succeeds" 'Updated: 1'
  else skip "go: set RF_TEST_GO=1 to include the (slow) Go build test"; fi

  if [ -n "${RF_TEST_TOOLCHAINS:-}" ]; then
    OUT="$(rf --yes toolchain nim)"
    assert_has "nim: pinned build + both package sets install" 'nimble install winim'
    assert_has "nim: builds a Linux binary" 'Nim builds Linux binaries'
    assert_has "nim: cross-compiles a Windows .exe with winim" 'Nim cross-compiles Windows .exe'
    OUT="$(rf --yes toolchain rust)"; assert_has "rust: rustup installs and builds a Linux binary" 'Rust builds Linux binaries'
    if command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1; then
      OUT="$(rf --yes toolchain rust windows)"; assert_has "rust: cross-compiles a Windows .exe" 'Rust cross-compiles Windows .exe'
    else skip "rust windows: mingw-w64 not installed"; fi
    OUT="$(rf --yes toolchain all)"; assert_lacks "toolchain all on a set-up machine fails nothing" 'failed|✖'
  else skip "toolchains: set RF_TEST_TOOLCHAINS=1 for real Nim + Rust installs and test builds (~400 MB)"; fi

  OUT="$(rf pins check)"; [ $? -eq 0 ] && ok "pins check: every pinned URL/commit/version still resolves" || nok "pins check" "$(grep -E "GONE|unpinned|CHANGED|Some pins" <<<"$OUT")"
  OUT="$(bash ci/pins-verify.sh 2>&1)"; [ $? -eq 0 ] && ok "pins-verify: $OUT" || nok "pins-verify" "$OUT"
}

shell_tests() {
  section "shell setup in real interactive zsh sessions"
  local l p
  for p in zsh fzf python3; do command -v "$p" >/dev/null 2>&1 || { skip "$p not installed"; return; }; done
  dpkg -s zsh-autosuggestions zsh-syntax-highlighting >/dev/null 2>&1 || { skip "zsh plugins not installed"; return; }
  # four independent files, each with its own throw-away homes: run together, report in order
  local d f; d="$(mktemp -d)"
  for f in shell-live shell-more-live engage-live prompt-parts; do
    [ "$f" = shell-live ] || command -v tmux >/dev/null 2>&1 || { echo "SKIP $f.py: tmux not installed" > "$d/$f"; continue; }
    { python3 -B -I "ci/helpers/$f.py" "$RF" 2>&1 | grep . || echo "FAIL $f.py printed nothing"; } > "$d/$f" &
    [ -z "${RF_SHELL_SEQ:-}" ] || wait
  done
  wait
  for f in shell-live shell-more-live engage-live prompt-parts; do
    case "$f" in prompt-parts) section "what the prompt shows" ;; shell-more-live) section "the same look in Bash, tmux and PowerShell" ;; engage-live) section "engagements, recording and safe history" ;; esac
    # a crash prints a traceback, not PASS/FAIL lines: that's a failure too
    while read -r l; do case "$l" in PASS*) ok "${l#PASS }" ;; FAIL*) nok "${l#FAIL }" ;; SKIP*) skip "${l#SKIP }" ;; *Error*) nok "$f.py crashed" "$l" ;; esac
    done < "$d/$f"
  done
  rm -rf "$d"
}

case "$GROUP" in
  shell)   shell_tests ;;
  static)  static_tests ;;
  cli)     cli_tests ;;
  ui)      ui_tests ;;
  network) network_tests ;;
  all)     static_tests; cli_tests; ui_tests; shell_tests; [ -n "${RF_TEST_NETWORK:-}" ] && network_tests ;;
  *) echo "usage: $0 [static|cli|ui|shell|network|all]"; exit 2 ;;
esac

echo; echo "────────────────────────────────────────"
echo "passed: $PASS   failed: $FAIL"
if [ "$FAIL" -gt 0 ]; then printf '  - %s\n' "${FAILED[@]}"; exit 1; fi
exit 0
