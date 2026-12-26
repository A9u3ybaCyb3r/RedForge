#!/usr/bin/env bash
# End-to-end test inside a throw-away Kali or Parrot container (run as root, repo mounted at /rf):
#   1. the full test suite (static + cli + arrow-key UI)
#   2. identity: default user (kali|parrot) builds the Exegol shell → init → rename → cleanup,
#      then checks the new user kept UID, groups, sudo, files, zsh and the prompt
#   3. shell: Starship + every extra installed for real on the renamed user
#
# Usage (from the repo):
#   docker run --rm --cap-add SYS_ADMIN -v "$PWD":/rf:ro kalilinux/kali-rolling bash /rf/ci/container-e2e.sh kali
#   docker run --rm --cap-add SYS_ADMIN -v "$PWD":/rf:ro parrotsec/core:latest  bash /rf/ci/container-e2e.sh parrot
# SYS_ADMIN is only used to unmount Docker's bind-mounted /etc/hosts and /etc/hostname and to set the
# container's own hostname, so the identity step edits real files the way it does on a VM.
set -u
DEF="${1:-kali}"; NEW=a9u3ybacyb3r; HOST=SithStalker; TMP_ADMIN=temp_admin
RF=/rf/redforge
P=0; F=0; FAILED=()
ok()  { P=$((P + 1)); echo "ok     - $1"; }
nok() { F=$((F + 1)); FAILED+=("$1"); echo "NOT OK - $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -25 | sed 's/^/         | /'; return 0; }
chk() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$n"; else nok "$n"; fi; }
as()  { local u="$1"; shift; su - "$u" -c "$*" 2>&1; }
strip() { sed 's/\x1b\[[0-9;]*[A-Za-z]//g'; }

. /etc/os-release
echo "═══ $PRETTY_NAME  ($(uname -m)) ═══"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null 2>&1
apt-get install -y -qq --no-install-recommends git curl ca-certificates python3 ncurses-bin sudo tmux powershell pipx golang-go procps \
  shellcheck file zsh xz-utils fzf zsh-autosuggestions zsh-syntax-highlighting passwd iproute2 >/dev/null 2>&1 \
  || { echo "apt install failed"; exit 2; }

# ── 1. test suite ─────────────────────────────────────────────
echo; echo "── test suite (static + cli + ui) ──"
cd /rf || exit 2
SUITE="$(mktemp -d)"; pids=(); rc=0   # the groups don't share anything, so run them side by side
for g in static cli ui; do bash ci/run-tests.sh "$g" > "$SUITE/$g" 2>&1 & pids+=($!); done
for g in "${pids[@]}"; do wait "$g" || rc=1; done
# real terminals with real timing: alone, one file at a time, or a busy machine makes them flaky
RF_SHELL_SEQ=1 bash ci/run-tests.sh shell > "$SUITE/shell" 2>&1 || rc=1
OUT="$(cat "$SUITE/static" "$SUITE/cli" "$SUITE/ui" "$SUITE/shell")"; rm -rf "$SUITE"
echo "$OUT" | grep -E '^NOT OK|^ok     - ui_tests|^passed' ; echo "$OUT" | grep -A12 '^NOT OK' | head -60
[ "$rc" -eq 0 ] && ok "test suite: $(echo "$OUT" | grep '^passed' | tr -s ' ' | paste -sd ';')" || nok "test suite failed"
cd /

# ── 2. identity ───────────────────────────────────────────────
echo; echo "── identity: $DEF → $TMP_ADMIN → $NEW ──"
umount /etc/hosts 2>/dev/null; umount /etc/hostname 2>/dev/null
[ -f /etc/hosts ] || printf '127.0.0.1\tlocalhost\n' > /etc/hosts
mkdir -p /usr/local/sbin
cat > /usr/local/sbin/hostnamectl <<'EOF'
#!/bin/sh
# container stand-in for systemd's hostnamectl
case "$1" in
  set-hostname) printf '%s\n' "$2" > /etc/hostname && hostname "$2" ;;
  *) cat /etc/hostname ;;
esac
EOF
chmod 755 /usr/local/sbin/hostnamectl
echo '%sudo ALL=(ALL:ALL) NOPASSWD: ALL' > /etc/sudoers.d/zz-container-test && chmod 440 /etc/sudoers.d/zz-container-test
getent group wireshark >/dev/null || groupadd -r wireshark
useradd -m -u 1000 -s /bin/bash -G sudo,dialout,plugdev,wireshark "$DEF" && echo "$DEF:$DEF" | chpasswd
as "$DEF" 'mkdir -p ~/engagements/acme && echo loot > ~/engagements/acme/notes.txt'
# settings that spell out the old home (like QTerminal's bookmarks path) — stage 3 must fix these
as "$DEF" 'mkdir -p ~/.config/qterminal.org && printf "[General]\nBookmarksFile=%s/.config/qterminal.org/qterminal_bookmarks.xml\n" "$HOME" > ~/.config/qterminal.org/qterminal.ini && echo "export PATH=\"\$PATH:$HOME/.local/bin\"" > ~/.zprofile'

OUT="$(as "$DEF" "printf 'y\n' | bash $RF shell --style classic --extras helpers" | strip)"
grep -q "Shell setup complete" <<<"$OUT" && ok "$DEF builds the Exegol-style shell (classic)" || nok "$DEF builds the shell" "$OUT"
[ "$(getent passwd "$DEF" | cut -d: -f7)" = "$(command -v zsh)" ] && ok "$DEF's login shell is now zsh" || nok "$DEF login shell zsh" "$(getent passwd "$DEF")"
BEFORE_UID="$(id -u "$DEF")"; BEFORE_GID="$(id -g "$DEF")"
BEFORE_GROUPS="$(id -nG "$DEF" | tr ' ' '\n' | grep -vx "$DEF" | sort | tr '\n' ' ')"
echo "   before: $(id "$DEF")"

OUT="$(as "$DEF" "printf '$HOST\n$NEW\n\nTempPass123!\nTempPass123!\n' | bash $RF identity init" | strip)"
grep -q "Log out, log back in as '$TMP_ADMIN'" <<<"$OUT" && ok "stage 1 (init) finishes" || nok "stage 1 (init) finishes" "$OUT"
[ "$(hostname)" = "$HOST" ] && [ "$(cat /etc/hostname)" = "$HOST" ] && ok "hostname is $HOST" || nok "hostname is $HOST" "$(hostname) / $(cat /etc/hostname)"
grep -qP "^127\.0\.1\.1\t$HOST$" /etc/hosts && ok "/etc/hosts maps 127.0.1.1 → $HOST" || nok "/etc/hosts" "$(cat /etc/hosts)"
[ -f /etc/hosts.redforge.bak ] && ok "/etc/hosts backed up" || nok "/etc/hosts backed up"
id -nG "$TMP_ADMIN" 2>/dev/null | grep -qw sudo && ok "temp admin created in group sudo" || nok "temp admin in sudo" "$(id "$TMP_ADMIN" 2>&1)"
grep -q "$NEW" /etc/redforge.conf && ok "plan saved in /etc/redforge.conf" || nok "plan saved" "$(cat /etc/redforge.conf 2>&1)"
OUT="$(as "$DEF" "bash $RF identity rename" | strip)"
grep -q "Log in as '$TMP_ADMIN' first" <<<"$OUT" && ok "rename refuses to run as the account being renamed" || nok "rename refuses as $DEF" "$OUT"

OUT="$(as "$TMP_ADMIN" "printf 'y\n' | bash $RF identity rename" | strip)"
grep -q "log in as '$NEW'" <<<"$OUT" && ok "stage 2 (rename) finishes" || nok "stage 2 (rename) finishes" "$OUT"

OUT="$(as "$NEW" "printf 'y\ny\nn\n' | bash $RF identity cleanup" | strip)"
grep -q "No default kali/parrot account" <<<"$OUT" && ok "stage 3 (cleanup) finishes" || nok "stage 3 (cleanup) finishes" "$OUT"
grep -q "These still point at /home/$DEF" <<<"$OUT" && ok "stage 3 lists settings still pointing at /home/$DEF" || nok "stage 3 lists old-home paths" "$OUT"
grep -qx "BookmarksFile=/home/$NEW/.config/qterminal.org/qterminal_bookmarks.xml" "/home/$NEW/.config/qterminal.org/qterminal.ini" \
  && grep -qx "export PATH=\"\$PATH:/home/$NEW/.local/bin\"" "/home/$NEW/.zprofile" \
  && ok "stage 3 rewrote them to /home/$NEW (QTerminal bookmarks, ~/.zprofile PATH)" || nok "stage 3 old-home paths" "$(cat "/home/$NEW/.config/qterminal.org/qterminal.ini" "/home/$NEW/.zprofile" 2>&1)"
ls "/home/$NEW/.config/redforge/"old-home-paths-*.tar.gz >/dev/null 2>&1 && ok "  backed up first" || nok "  old-home paths backup"

echo "   after:  $(id "$NEW" 2>&1)"
! id "$DEF" >/dev/null 2>&1 && ok "user '$DEF' no longer exists" || nok "user '$DEF' gone"
! id "$TMP_ADMIN" >/dev/null 2>&1 && [ ! -d "/home/$TMP_ADMIN" ] && ok "temp admin and its home removed" || nok "temp admin removed"
[ "$(id -u "$NEW")" = "$BEFORE_UID" ] && ok "same UID ($BEFORE_UID)" || nok "same UID" "$(id "$NEW")"
[ "$(id -g "$NEW")" = "$BEFORE_GID" ] && [ "$(id -gn "$NEW")" = "$NEW" ] && ok "same primary GID, group renamed to $NEW" || nok "primary group" "$(id "$NEW")"
AFTER_GROUPS="$(id -nG "$NEW" | tr ' ' '\n' | grep -vx "$NEW" | sort | tr '\n' ' ')"
[ "$AFTER_GROUPS" = "$BEFORE_GROUPS" ] && ok "same supplementary groups ($AFTER_GROUPS)" || nok "same groups" "before: $BEFORE_GROUPS"$'\n'"after:  $AFTER_GROUPS"
[ -d "/home/$NEW" ] && [ ! -e "/home/$DEF" ] && ok "home moved to /home/$NEW" || nok "home moved" "$(ls -la /home)"
[ "$(as "$NEW" 'cat ~/engagements/acme/notes.txt')" = loot ] && ok "files came along" || nok "files came along"
[ -z "$(find "/home/$NEW" ! -user "$NEW" 2>/dev/null | head -1)" ] && ok "everything in the home is owned by $NEW" || nok "ownership" "$(find "/home/$NEW" ! -user "$NEW" | head)"
[ "$(getent passwd "$NEW" | cut -d: -f6,7)" = "/home/$NEW:$(command -v zsh)" ] && ok "home dir and zsh login shell in /etc/passwd" || nok "passwd entry" "$(getent passwd "$NEW")"
as "$NEW" 'sudo -n true' >/dev/null && ok "$NEW can use sudo" || nok "$NEW sudo"
OUT="$(as "$NEW" "TERM=xterm-256color zsh -i -c 'print -P -- \$PROMPT'" | strip)"
grep -q "┌──($NEW💀$HOST)-\[~\]" <<<"$OUT" && ok "the Exegol-style prompt shows ┌──($NEW💀$HOST)-[~]" || nok "prompt after rename" "$OUT"
grep -q '^# redforge-prompt-start' "/home/$NEW/.zshrc" && ok ".zshrc with the prompt came along" || nok ".zshrc came along"
OUT="$(as "$NEW" "bash $RF identity status" | strip)"
grep -q "already on a custom user" <<<"$OUT" && ok "identity status: nothing left to do" || nok "identity status" "$OUT"

# ── 2b. identity username: the same 3 stages, hostname left alone
echo; echo "── identity username: labuser → helper2 → operator (hostname unchanged) ──"
useradd -m -s /bin/bash -G sudo,video labuser && echo marker > /home/labuser/keep.txt && chown labuser: /home/labuser/keep.txt
as labuser 'echo "export PATH=\"\$PATH:/home/labuser/bin\"" > ~/.profile_rf'
LUID="$(id -u labuser)"; HBEFORE="$(hostname)"
OUT="$(as labuser "printf 'operator\nhelper2\nHelperPass1!\nHelperPass1!\n' | bash $RF identity username" | strip)"
id helper2 >/dev/null 2>&1 && id -nG helper2 | grep -qw sudo && ok "username stage 1: temp admin helper2 created in sudo" || nok "username stage 1" "$OUT"
grep -q "Hostname" <<<"$OUT" && nok "  stage 1 asked for a hostname" "$OUT" || ok "  no hostname question"
[ "$(hostname)" = "$HBEFORE" ] && ok "  hostname unchanged ($HBEFORE)" || nok "  hostname unchanged" "$(hostname)"
grep -q 'RF_OLD_USER="labuser"' /etc/redforge.conf && grep -q 'RF_NEW_USER="operator"' /etc/redforge.conf && ok "  plan saved: labuser → operator" || nok "  plan saved" "$(cat /etc/redforge.conf 2>&1)"
OUT="$(as labuser "bash $RF identity status" | strip)"
grep -q "log in as 'helper2'" <<<"$OUT" && ok "  status tells labuser to log in as helper2" || nok "  status after stage 1" "$OUT"
OUT="$(as helper2 "printf 'y\n' | bash $RF identity rename" | strip)"
id operator >/dev/null 2>&1 && ! id labuser >/dev/null 2>&1 && [ "$(id -u operator)" = "$LUID" ] && ok "username stage 2: labuser renamed to operator (same UID)" || nok "username stage 2" "$OUT"
id -nG operator 2>/dev/null | grep -qw video && ok "  groups kept (sudo, video)" || nok "  groups kept" "$(id operator 2>&1)"
[ "$(stat -c %U /home/operator/keep.txt 2>/dev/null)" = operator ] && ok "  home moved to /home/operator, files owned by operator" || nok "  home moved"
OUT="$(as operator "printf 'y\ny\nn\n' | bash $RF identity cleanup" | strip)"
! id helper2 >/dev/null 2>&1 && ok "username stage 3: cleanup removed helper2" || nok "username stage 3" "$OUT"
grep -qx 'export PATH="$PATH:/home/operator/bin"' /home/operator/.profile_rf && ok "  /home/labuser paths rewritten to /home/operator" || nok "  username old-home paths" "$OUT"

# ── 2c. wallpaper + login background: real XFCE settings (xfconfd over D-Bus) + a Kali-style greeter config
echo; echo "── wallpaper: XFCE desktop + LightDM GTK greeter ──"
apt-get install -y -qq xfconf dbus >/dev/null 2>&1 || apt-get install -y -qq xfconf dbus-daemon >/dev/null 2>&1
mkdir -p /etc/lightdm
printf '[greeter]\nbackground = /usr/share/desktop-base/kali-theme/login/background\ntheme-name = Kali-Dark\n#user-background = true\nclock-format = %%d %%b, %%H:%%M\n' > /etc/lightdm/lightdm-gtk-greeter.conf
cp /etc/lightdm/lightdm-gtk-greeter.conf /tmp/greeter.orig
XP=/backdrop/screen0/monitorVirtual-1/workspace0
cat > /tmp/wp-test.sh <<WPEOF
#!/bin/bash
export XDG_CURRENT_DESKTOP=XFCE
if [ "\$1" = apply ]; then
  xfconf-query -c xfce4-desktop -n -p $XP/last-image -t string -s /usr/share/old-wallpaper.jpg
  bash $RF wallpaper "\${@:2}"
else
  bash $RF wallpaper restore "\${@:2}"
fi
echo "XF=\$(xfconf-query -c xfce4-desktop -p $XP/last-image) STYLE=\$(xfconf-query -c xfce4-desktop -p $XP/image-style 2>/dev/null)"
WPEOF
chmod 755 /tmp/wp-test.sh
if command -v xfconf-query >/dev/null && command -v dbus-run-session >/dev/null; then
  OUT="$(as "$NEW" "dbus-run-session -- /tmp/wp-test.sh apply" | strip)"
  IMG=/usr/share/backgrounds/redforge/Sith-Darkside-Hacker.png
  [ "$(stat -c %a "$IMG" 2>/dev/null)" = 644 ] && cmp -s "$IMG" /rf/assets/wallpapers/Sith-Darkside-Hacker.png && ok "image installed to $IMG (644, identical)" || nok "image installed" "$OUT"
  grep -q "XF=$IMG STYLE=5" <<<"$OUT" && ok "XFCE wallpaper set (zoomed)" || nok "XFCE wallpaper set" "$OUT"
  G=/etc/lightdm/lightdm-gtk-greeter.conf
  [ "$(grep -c '^background' $G)" = 1 ] && grep -qx "background = $IMG" $G && ok "greeter: background points at the image (one line)" || nok "greeter background" "$(cat $G)"
  grep -qx 'user-background = false' $G && [ "$(grep -c 'user-background' $G)" = 1 ] && ok "greeter: user-background = false (commented line replaced)" || nok "greeter user-background" "$(cat $G)"
  grep -qx 'theme-name = Kali-Dark' $G && grep -q '^clock-format' $G && ok "greeter: other settings kept" || nok "greeter other settings" "$(cat $G)"
  cmp -s $G.redforge.bak /tmp/greeter.orig && ok "greeter: original backed up to .redforge.bak" || nok "greeter backup"
  OUT="$(as "$NEW" "dbus-run-session -- /tmp/wp-test.sh restore" | strip)"
  grep -q "XF=/usr/share/old-wallpaper.jpg" <<<"$OUT" && ok "restore: previous XFCE wallpaper back" || nok "restore desktop" "$OUT"
  cmp -s $G /tmp/greeter.orig && ok "restore: greeter config back to the original" || nok "restore greeter" "$(cat $G)"
  # only one of the two
  OUT="$(as "$NEW" "dbus-run-session -- /tmp/wp-test.sh apply --desktop-only" | strip)"
  grep -q "XF=$IMG STYLE=5" <<<"$OUT" && cmp -s $G /tmp/greeter.orig && ok "--desktop-only: wallpaper set, login screen untouched" || nok "--desktop-only" "$OUT"$'\n'"$(cat $G)"
  OUT="$(as "$NEW" "dbus-run-session -- /tmp/wp-test.sh restore --desktop-only" | strip)"
  grep -q "XF=/usr/share/old-wallpaper.jpg" <<<"$OUT" && cmp -s $G /tmp/greeter.orig && ok "restore --desktop-only: wallpaper back, login screen untouched" || nok "restore --desktop-only" "$OUT"
  OUT="$(as "$NEW" "dbus-run-session -- /tmp/wp-test.sh apply --login-only" | strip)"
  grep -q "XF=/usr/share/old-wallpaper.jpg" <<<"$OUT" && grep -qx "background = $IMG" $G && ok "--login-only: login screen set, desktop untouched" || nok "--login-only" "$OUT"$'\n'"$(cat $G)"
  OUT="$(as "$NEW" "dbus-run-session -- /tmp/wp-test.sh restore --login-only" | strip)"
  grep -q "XF=/usr/share/old-wallpaper.jpg" <<<"$OUT" && cmp -s $G /tmp/greeter.orig && ok "restore --login-only: login screen back, desktop untouched" || nok "restore --login-only" "$OUT"$'\n'"$(cat $G)"
else
  nok "wallpaper test needs xfconf + dbus-run-session (apt install failed)"
fi

# ── 2d. custom tools: real installs of tools RedForge doesn't ship, one per install method
echo; echo "── custom tools: apt, pipx from git, git clone ──"
OUT="$(as "$NEW" "bash $RF add-tool --name Cowsay --cmd 'apt install cowsay' --category system --install --yes" | strip)"
dpkg -s cowsay >/dev/null 2>&1 && ok "custom apt tool: 'apt install cowsay' added and installed" || nok "custom apt tool" "$OUT"
OUT="$(as "$NEW" "bash $RF add-tool --name 'Sample Project' --cmd 'pipx install git+https://github.com/pypa/sampleproject' --category web --install --yes" | strip)"
as "$NEW" "pipx list --short" 2>/dev/null | grep -q '^sampleproject' && ok "custom pipx tool from git installed" || nok "custom pipx tool" "$OUT"
OUT="$(as "$NEW" "bash $RF add-tool --name Hello-World --cmd 'git clone https://github.com/octocat/Hello-World' --category web --install --yes" | strip)"
[ -d "/home/$NEW/Desktop/Tools/Hello-World/.git" ] && ok "custom git tool cloned into ~/Desktop/Tools" || nok "custom git tool" "$OUT"
OUT="$(as "$NEW" "bash $RF outdated --all web" | strip)"
grep -qE 'Sample Project +pipx .*current' <<<"$OUT" && grep -qE 'Hello-World +git .*current' <<<"$OUT" && ok "outdated: both are current right after installing" || nok "outdated on custom tools" "$OUT"
as "$NEW" "git -C ~/Desktop/Tools/Hello-World checkout -q --detach HEAD~1"
OUT="$(as "$NEW" "bash $RF --yes update hello_world" | strip)"
grep -q 'Updated: 1' <<<"$OUT" && ok "update brings a custom git tool forward" || nok "update custom git tool" "$OUT"
OUT="$(as "$NEW" "bash $RF --yes uninstall cowsay; bash $RF --yes uninstall sample_project; bash $RF --yes uninstall hello_world" | strip)"
! dpkg -s cowsay 2>/dev/null | grep -q 'ok installed' && [ ! -e "/home/$NEW/Desktop/Tools/Hello-World" ] && ! as "$NEW" "pipx list --short" 2>/dev/null | grep -q '^sampleproject' \
  && ok "uninstall removes all three" || nok "uninstall custom tools" "$OUT"
for c in cowsay sample_project hello_world; do as "$NEW" "bash $RF custom remove $c" >/dev/null; done
grep -q '^\[' "/home/$NEW/.config/redforge/custom-tools.conf" && nok "custom remove empties the list" "$(cat "/home/$NEW/.config/redforge/custom-tools.conf")" || ok "custom remove empties the list"

# ── 3. shell: Starship + every extra, real installs ───────────
echo; echo "── shell: Starship + extras on $NEW ──"
OUT="$(as "$NEW" "bash $RF shell --style starship --theme matrix --extras helpers,zoxide,eza,atuin,toolcolors" | strip)"
echo "$OUT" | grep -E '✖|▲|Prompt:' | sed 's/^/   /'
for c in starship zoxide eza rlwrap; do chk "$c installed" command -v "$c"; done
# atuin comes and goes in the repos: either it's installed, or it's announced and really left out
if command -v atuin >/dev/null || apt-cache show atuin >/dev/null 2>&1; then chk "atuin installed" command -v atuin
elif grep -q "atuin isn't available in this distro's apt repos" <<<"$OUT" && ! grep -q 'extras:.*atuin' <<<"$OUT" \
  && grep -qx 'EXTRAS="helpers zoxide eza toolcolors"' "/home/$NEW/.config/redforge/shell.conf" && ! grep -q 'atuin init' "/home/$NEW/.zshrc"; then ok "atuin not in this distro's repos — announced and skipped"
else nok "atuin skipped cleanly" "$OUT"; fi
{ command -v bat || command -v batcat; } >/dev/null && ok "bat installed" || nok "bat installed"
OUT="$(as "$NEW" "TERM=xterm-256color zsh -i -c 'whence -p batcat bat | head -1; echo if | \$(whence -p batcat bat | head -1) -p --color=always -l bash; mkdir -p ~/x/sub; eza --color=always ~/x; command ls --color=always ~/x; echo b | fzf -f b'" 2>&1 | cat -v)"
grep -q '1;38;5;118mif' <<<"$OUT" && [ "$(grep -c '38;5;118;1msub\|1;38;5;118msub' <<<"$OUT")" = 2 ] && grep -qx b <<<"$OUT" && ! grep -qi 'unknown theme\|invalid' <<<"$OUT" \
  && ok "ls, eza, fzf and bat use the theme's colors" || nok "toolcolors" "$OUT"
if command -v starship >/dev/null; then
  grep -q 'STYLE="starship"' "/home/$NEW/.config/redforge/shell.conf" && ok "Starship chosen and saved" || nok "Starship saved" "$OUT"
  grep -q "RedForge theme 'matrix'" "/home/$NEW/.config/starship.toml" && ok "starship.toml generated in the matrix theme" || nok "starship.toml (matrix)" "$(head -3 "/home/$NEW/.config/starship.toml" 2>&1)"
  OUT2="$(as "$NEW" "bash $RF shell --style starship --preset tokyo-night --extras helpers,zoxide,eza,atuin" | strip)"
  [ -s "/home/$NEW/.config/starship.toml" ] && ! grep -q "RedForge theme" "/home/$NEW/.config/starship.toml" && grep -q "preset tokyo-night" <<<"$OUT2" \
    && ok "switching to a Starship preset replaces an existing starship.toml" || nok "preset over existing starship.toml" "$OUT2"
  ls "/home/$NEW/.config/"starship.toml.bak.* >/dev/null 2>&1 && ok "previous starship.toml backed up" || nok "starship.toml backup"
  for f in fonts-powerline fonts-nerd-symbols; do
    if dpkg -s "$f" >/dev/null 2>&1; then ok "$f installed for the glyphs"
    elif ! apt-cache show "$f" >/dev/null 2>&1 && grep -q "$f (not in this distro's apt repos)" <<<"$OUT$OUT2"; then ok "$f not in this distro's repos — skipped cleanly"
    else nok "$f installed"; fi
  done
  OUT="$(as "$NEW" "TERM=xterm-256color zsh -i -c 'print -r -- \"PROMPT=\$PROMPT\"; whence -w z ll _atuin_preexec; echo; starship prompt'" | strip)"
  grep -q 'PROMPT=.*starship prompt' <<<"$OUT" && grep -q 'z: function' <<<"$OUT" && ok "zsh loads Starship (PROMPT runs starship) and zoxide" || nok "zsh loads Starship/zoxide" "$OUT"
  grep -q 'll: alias' <<<"$OUT" && ok "eza aliases active" || nok "eza aliases" "$OUT"
  ! command -v atuin >/dev/null || { grep -q '_atuin_preexec: function' <<<"$OUT" && ok "atuin bound in zsh" || nok "atuin bound" "$OUT"; }
  grep -q '~' <<<"$OUT" && ok "Starship prompt renders" || nok "Starship prompt renders" "$OUT"
else
  grep -q "keeping the Classic prompt" <<<"$OUT" && ok "no Starship package here — falls back to Classic cleanly" || nok "starship fallback" "$OUT"
fi
zsh -n "/home/$NEW/.zshrc" && ok ".zshrc parses" || nok ".zshrc parses"

# ── 3b. root's shell, then removing it all ──
echo; echo "── shell: root's own zsh, shell remove ──"
[ -f /root/.zshrc ] || cp /etc/skel/.zshrc /root/.zshrc 2>/dev/null || echo '# root' > /root/.zshrc
printf '\nexport ROOTS_OWN=1\n' >> /root/.zshrc; cp /root/.zshrc /tmp/root.orig
OUT="$(as "$NEW" "bash $RF shell --style classic --theme matrix --extras helpers,toolcolors --root" | strip)"
[ -s /root/.config/bat/themes/RedForge.tmTheme ] && [ "$(stat -c %U /root/.config/bat/themes/RedForge.tmTheme)" = root ] && grep -q '^export LS_COLORS=' /root/.zshrc && ok "root gets the matching colors too" || nok "root's toolcolors" "$OUT"
grep -q "RF_US='196'" /root/.zshrc && grep -q "RF_US='46'" "/home/$NEW/.zshrc" && ok "root's shell gets the style with a red user; yours keeps the theme" || nok "root's shell styled" "$OUT"
[ "$(stat -c %U /root/.zshrc)" = root ] && [ -z "$(find "/home/$NEW" -maxdepth 3 -user root -newer /tmp/root.orig 2>/dev/null)" ] && ok "no file changes owner" || nok "file owners" "$(find "/home/$NEW" -maxdepth 3 -user root 2>&1)"
echo 'print -P -- "$PROMPT"; print own=$ROOTS_OWN' > /tmp/show-prompt.zsh; chmod 644 /tmp/show-prompt.zsh
OUT="$(as "$NEW" "SHELL=/usr/bin/zsh TERM=xterm-256color sudo -s zsh -i -c 'source /tmp/show-prompt.zsh'")"
grep -q $'\e\\[38;5;196mroot' <<<"$OUT" && grep -q 'own=1' <<<"$OUT" && ok "sudo -s shows a red root prompt" || nok "sudo -s prompt" "$(cat -v <<<"$OUT")"
OUT="$(as "$NEW" "bash $RF shell --theme blood --colors frame=33 --show target,git,clock" | strip)"
grep -q "RF_SHOW=' target git clock '" /root/.zshrc && grep -q "RF_SHOW=' target git clock '" "/home/$NEW/.zshrc" && grep -q "RF_FR='33'" "/home/$NEW/.zshrc" && grep -q "RF_FR='196'" /root/.zshrc && ok "root's prompt shows the same parts; its frame stays red with your own colors" || nok "root follows --show" "$OUT"
grep -q 'theme: custom' /root/.zshrc && ok "changing your theme updates root's shell too" || nok "root follows theme changes" "$OUT"
cp "/home/$NEW/.bashrc" /tmp/bashrc.orig; cp /root/.bashrc /tmp/root-bashrc.orig 2>/dev/null || : > /tmp/root-bashrc.orig
apt-get remove -y -qq tmux powershell >/dev/null 2>&1   # RedForge has to install them itself here
OUT="$(as "$NEW" "bash $RF shell --also bash,tmux,pwsh" | strip)"
command -v tmux >/dev/null && command -v pwsh >/dev/null && ok "--also has tmux and PowerShell installed" || nok "--also installs" "$OUT"
grep -q 'redforge-bash-start' "/home/$NEW/.bashrc" && grep -q 'redforge-tmux-start' "/home/$NEW/.tmux.conf" && grep -q 'redforge-pwsh-start' "/home/$NEW/.config/powershell/Microsoft.PowerShell_profile.ps1" && ok "Bash, tmux and PowerShell get the look" || nok "--also writes" "$OUT"
grep -q "RF_FR='.*;196m" /root/.bashrc && ! grep -q "RF_FR='.*;196m" "/home/$NEW/.bashrc" && [ ! -e /root/.tmux.conf ] && ok "root's bash gets a red frame; root's tmux is left alone" || nok "root's bash" "$OUT"
OUT="$(as "$NEW" "bash $RF shell --extras helpers,engage,safehist" | strip)"
OUT+="$(as "$NEW" "SHELL=/usr/bin/zsh TERM=xterm-256color script -qec \"zsh -i -c 'engage client1 --target 10.9.8.7 --domain corp.local'\" /dev/null" | strip)"
[ "$(stat -c %a:%U "/home/$NEW/engagements/client1")" = "700:$NEW" ] && grep -qx 'TARGET=10.9.8.7' "/home/$NEW/engagements/client1/engagement.conf" && ok "engage creates the client's private folder and saves the target" || nok "engage" "$OUT"
OUT="$(as "$NEW" "SHELL=/usr/bin/zsh TERM=xterm-256color sudo -s zsh -i -c 'engage beta'" 2>&1 | strip)"
grep -q 'run it as your own user' <<<"$OUT" && [ ! -e /root/engagements ] && ok "a sudo root shell can't create engagements as root" || nok "engage in a root shell" "$OUT"
OUT="$(as "$NEW" "bash $RF --yes shell remove" | strip)"
[ ! -e "/home/$NEW/.config/bat" ] && [ ! -e /root/.config/bat ] && ok "shell remove takes bat's theme out" || nok "shell remove and bat" "$OUT"
[ ! -e "/home/$NEW/.config/redforge/engage.py" ] && [ ! -e /root/.config/redforge/engage.py ] && [ -d "/home/$NEW/engagements/client1" ] && ok "shell remove takes engage out and keeps the engagement" || nok "shell remove and engage" "$OUT"
diff /tmp/bashrc.orig "/home/$NEW/.bashrc" && [ ! -e "/home/$NEW/.tmux.conf" ] && diff /tmp/root-bashrc.orig /root/.bashrc && ok "shell remove gives both ~/.bashrc files back" || nok "shell remove for bash" "$OUT"
! grep -q 'redforge-prompt' "/home/$NEW/.zshrc" && zsh -n "/home/$NEW/.zshrc" && ok "shell remove cleans your ~/.zshrc" || nok "shell remove" "$OUT"
diff <(grep . /tmp/root.orig) <(grep . /root/.zshrc) >/dev/null && ok "shell remove gives root its original ~/.zshrc back" || nok "shell remove for root" "$OUT"$'\n'"$(diff /tmp/root.orig /root/.zshrc)"

echo; echo "════ $PRETTY_NAME: passed $P  failed $F ════"
[ "$F" -eq 0 ] || printf '  - %s\n' "${FAILED[@]}"
exit $(( F > 0 ))
