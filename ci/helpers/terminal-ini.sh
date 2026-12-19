#!/bin/bash
# Exercises the QTerminal background code from ./redforge on a throwaway qterminal.ini:
#   1. QTerminal closed → the ini is edited at once (backup taken, other settings untouched)
#   2. QTerminal open   → the change waits, then lands right after the (fake) QTerminal exits
# Usage: terminal-ini.sh <path-to-redforge>    Prints "PASS <what>" / "FAIL <what>" lines.
# shellcheck disable=SC1090,SC2034
set -u
RF="$1"
command -v pgrep >/dev/null 2>&1 || { echo "PASS skipped: no pgrep here (procps not installed)"; exit 0; }
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
HOME="$W/home"; DRY_RUN=false; GREEN="" DIM="" NC="" CYAN="" YELLOW="" RED="" BOLD="" BRAND=""
mkdir -p "$HOME/.config/qterminal.org" "$W/bin" "$W/pbin"
printf '[General]\nfontSize=10\nTerminalTransparency=5\ncolorScheme=Kali-Dark\n[DropMode]\nHeight=45\n' > "$HOME/.config/qterminal.org/qterminal.ini"
info() { echo "  info: $*"; }; note() { :; }; warn() { echo "  warn: $*"; }; error() { echo "  error: $*"; }; ensure_sudo() { :; }
source <(sed -n '/^QTERM_SCHEME_NAME=/,/^cmd_terminal()/p' "$RF" | sed '$d')
INI="$QTERM_INI"
t() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; cat "$INI"; fi; }

# a pgrep that only sees our fake QTerminal (the machine running the tests may have a real one open)
cp "$(command -v sleep)" "$W/bin/qterminal"
printf '#!/bin/bash\nexec %s -f "^%s/bin/qterminal" >/dev/null\n' "$(command -v pgrep)" "$W" > "$W/pbin/pgrep"
chmod +x "$W/pbin/pgrep"; PATH="$W/pbin:$PATH"; hash -r

term_set RedForge-Blood 10 >/dev/null
t "closed: scheme + transparency written" "grep -qx colorScheme=RedForge-Blood '$INI' && grep -qx TerminalTransparency=10 '$INI'"
t "closed: other settings and sections kept" "grep -qx fontSize=10 '$INI' && grep -qx Height=45 '$INI' && [ \"\$(grep -c '^\[' '$INI')\" = 2 ]"
t "closed: qterminal.ini backed up" "ls '$INI'.bak.* >/dev/null 2>&1"
t "the original (Kali-Dark, 5%) is remembered for 'kali'" "grep -qx colorScheme=Kali-Dark '$TERM_PREV' && grep -qx TerminalTransparency=5 '$TERM_PREV'"

"$W/bin/qterminal" 3 &
sleep 0.3
term_set RedForge-Black 0 >/dev/null
t "open: nothing written while QTerminal runs" "grep -qx colorScheme=RedForge-Blood '$INI'"
wait; sleep 3
t "open: written right after QTerminal closes" "grep -qx colorScheme=RedForge-Black '$INI' && grep -qx TerminalTransparency=0 '$INI'"
t "open: pending marker cleaned up" "[ ! -e '$TERM_PIDF' ]"
t "the original is still Kali-Dark after two changes" "grep -qx colorScheme=Kali-Dark '$TERM_PREV'"
