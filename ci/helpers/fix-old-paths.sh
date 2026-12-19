#!/bin/bash
# Runs './redforge --yes identity fix-paths <old>' against a throwaway home folder and checks that
# settings pointing at /home/<old> now point at the new home — and that nothing else changed.
# Usage: fix-old-paths.sh <path-to-redforge>    Prints "PASS <what>" / "FAIL <what>" lines.
# shellcheck disable=SC2088,SC2034
set -u
RF="$1"
OLD="rfold$$"; NEW="$(whoami)"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
H="$W/home"
mkdir -p "$H/.config/qterminal.org" "$H/.local/bin" "$H/.local/share/pipx/venvs/x/bin" "$H/Desktop" "$W/bin" "$W/pbin"
printf '[General]\nBookmarksFile=/home/%s/.config/qterminal.org/qterminal_bookmarks.xml\nfontSize=10\n' "$OLD" > "$H/.config/qterminal.org/qterminal.ini"
printf 'export PATH="$PATH:/home/%s/.local/bin"\nexport X=/home/%sx/keep\n' "$OLD" "$OLD" > "$H/.zshrc"
printf '#!/home/%s/.local/share/pipx/venvs/x/bin/python\n' "$OLD" > "$H/.local/share/pipx/venvs/x/bin/tool"
printf 'notes about /home/%s/\n' "$OLD" > "$H/Desktop/notes.txt"
printf 'cd /home/%s\n' "$OLD" > "$H/.zsh_history"
printf 'export PATH=/home/%s/bin\n' "$OLD" > "$H/.zshrc.bak.123"
ln -s "/home/$OLD/.local/share/pipx/venvs/x/bin/tool" "$H/.local/bin/tool"
t() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fi; }

# a pgrep that only sees our fake QTerminal (the machine running the tests may have a real one open)
cp "$(command -v sleep)" "$W/bin/qterminal"
printf '#!/bin/bash\nfor a; do case "$a" in qterminal) exec %s -f "^%s/bin/qterminal" >/dev/null ;; esac; done\nexit 1\n' "$(command -v pgrep 2>/dev/null || echo false)" "$W" > "$W/pbin/pgrep"
chmod +x "$W/pbin/pgrep"
"$W/bin/qterminal" 3 &
sleep 0.3

OUT="$(PATH="$W/pbin:$PATH" HOME="$H" XDG_CONFIG_HOME="$H/.config" NO_TUI=1 bash "$RF" --no-color --yes identity fix-paths "$OLD" </dev/null 2>&1)"
t "lists what it will change" "grep -q 'These still point at /home/$OLD' <<<\"\$OUT\""
t "~/.zshrc PATH line now uses the new home" "grep -qx 'export PATH=\"\$PATH:/home/$NEW/.local/bin\"' '$H/.zshrc'"
t "a look-alike path (/home/${OLD}x) is left alone" "grep -qx 'export X=/home/${OLD}x/keep' '$H/.zshrc'"
t "pipx launcher shebang fixed" "head -1 '$H/.local/share/pipx/venvs/x/bin/tool' | grep -q '^#!/home/$NEW/'"
t "link retargeted to the new home" "[ \"\$(readlink '$H/.local/bin/tool')\" = '/home/$NEW/.local/share/pipx/venvs/x/bin/tool' ]"
t "Desktop files, shell history and backups untouched" "grep -q '/home/$OLD/' '$H/Desktop/notes.txt' && grep -q '/home/$OLD' '$H/.zsh_history' && grep -q '/home/$OLD/' '$H/.zshrc.bak.123'"
t "backup archive written" "ls '$H/.config/redforge/'old-home-paths-*.tar.gz >/dev/null 2>&1 && tar -tzf '$H/.config/redforge/'old-home-paths-*.tar.gz | grep -qx .zshrc"
t "QTerminal open: its file waits" "grep -q 'BookmarksFile=/home/$OLD/' '$H/.config/qterminal.org/qterminal.ini'"
wait; sleep 3
t "QTerminal closed: bookmarks path fixed right after" "grep -qx 'BookmarksFile=/home/$NEW/.config/qterminal.org/qterminal_bookmarks.xml' '$H/.config/qterminal.org/qterminal.ini' && grep -qx fontSize=10 '$H/.config/qterminal.org/qterminal.ini'"
OUT="$(PATH="$W/pbin:$PATH" HOME="$H" NO_TUI=1 bash "$RF" --no-color --yes identity fix-paths "$OLD" </dev/null 2>&1)"
t "second run: nothing left to fix" "grep -q 'Nothing in your settings points at /home/$OLD' <<<\"\$OUT\""
