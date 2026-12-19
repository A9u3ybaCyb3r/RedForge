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
apt-get install -y -qq --no-install-recommends git curl ca-certificates python3 ncurses-bin sudo pipx golang-go procps \
  shellcheck file zsh xz-utils fzf zsh-autosuggestions zsh-syntax-highlighting passwd iproute2 >/dev/null 2>&1 \
  || { echo "apt install failed"; exit 2; }

# ── 1. test suite ─────────────────────────────────────────────
echo; echo "── test suite (static + cli + ui) ──"
cd /rf && OUT="$(bash ci/run-tests.sh 2>&1)"; rc=$?
echo "$OUT" | grep -E '^NOT OK|^ok     - ui_tests|^passed' ; echo "$OUT" | grep -A12 '^NOT OK' | head -60
[ "$rc" -eq 0 ] && ok "test suite: $(echo "$OUT" | grep '^passed' | tr -s ' ')" || nok "test suite failed"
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

OUT="$(as "$NEW" "printf 'y\nn\n' | bash $RF identity cleanup" | strip)"
grep -q "No default kali/parrot account" <<<"$OUT" && ok "stage 3 (cleanup) finishes" || nok "stage 3 (cleanup) finishes" "$OUT"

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

# ── 3. shell: Starship + every extra, real installs ───────────
echo; echo "── shell: Starship + extras on $NEW ──"
OUT="$(as "$NEW" "bash $RF shell --style starship --theme matrix --extras helpers,zoxide,eza,atuin" | strip)"
echo "$OUT" | grep -E '✖|▲|Prompt:' | sed 's/^/   /'
for c in starship zoxide eza atuin rlwrap; do chk "$c installed" command -v "$c"; done
{ command -v bat || command -v batcat; } >/dev/null && ok "bat installed" || nok "bat installed"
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
  grep -q '_atuin_preexec: function' <<<"$OUT" && ok "atuin bound in zsh" || nok "atuin bound" "$OUT"
  grep -q '~' <<<"$OUT" && ok "Starship prompt renders" || nok "Starship prompt renders" "$OUT"
else
  grep -q "keeping the Classic prompt" <<<"$OUT" && ok "no Starship package here — falls back to Classic cleanly" || nok "starship fallback" "$OUT"
fi
zsh -n "/home/$NEW/.zshrc" && ok ".zshrc parses" || nok ".zshrc parses"

echo; echo "════ $PRETTY_NAME: passed $P  failed $F ════"
[ "$F" -eq 0 ] || printf '  - %s\n' "${FAILED[@]}"
exit $(( F > 0 ))
