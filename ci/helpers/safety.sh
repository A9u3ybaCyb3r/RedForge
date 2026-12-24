#!/bin/bash
# Wallpaper restore must never run a saved path, and the VirtualBox installer must run from a
# private folder and clean up. System commands are stubs. Usage: safety.sh <path-to-redforge>
# shellcheck disable=SC1090,SC2034,SC2016,SC2317,SC2329
set -u
RF="$1"; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
fn() { sed -n "/^$1() {/,/^}/p" "$RF"; }
source <(fn wp_restore; fn _vbox_iso_install)
DRY_RUN=false; DIM=""; NC=""; section() { :; }; info() { :; }; note() { :; }; warn() { :; }; dry_or_run() { :; }
gsettings() { printf '%s\n' "$4" >> "$W/set"; }

WP_PREV="$W/prev"; evil="'file:///x/\$(touch $W/pwned) it.png'"
printf 'gnome\t%s\nmate\t%s\n' "$evil" "$evil" > "$WP_PREV"
wp_restore desktop >/dev/null 2>&1
if [ ! -e "$W/pwned" ]; then echo "PASS wallpaper restore doesn't run code from a saved path"; else echo "FAIL wallpaper restore ran code from a saved path"; fi
if [ "$(sort -u "$W/set" 2>/dev/null)" = "$evil" ]; then echo "PASS wallpaper restore hands back the exact saved value"; else echo "FAIL wallpaper restore value: $(cat "$W/set" 2>&1)"; fi

export TMPDIR="$W/tmp"; mkdir "$TMPDIR"
rf_wget() { : > "${*: -1}"; }
sudo() {
  case "$1" in
    dmidecode) echo "String 1: vboxVer_7.0.10" ;;
    mount) printf '#!/bin/sh\necho "$0 $*" > "%s/ran"; stat -c %%a "$(dirname "$0")" >> "%s/ran"; exit 3\n' "$W" "$W" > "${*: -1}/VBoxLinuxAdditions.run" ;;
    umount) rm -f "$2/VBoxLinuxAdditions.run" ;;
    /sbin/*) : ;;
    *) "$@" ;;
  esac
}
_vbox_iso_install >/dev/null 2>&1; rc=$?
if grep -q "^$TMPDIR/.*/VBoxLinuxAdditions.run install --force" "$W/ran" && grep -qx 700 "$W/ran"; then echo "PASS VirtualBox installer runs from a private folder"; else echo "FAIL VirtualBox installer: $(cat "$W/ran" 2>&1)"; fi
if [ "$rc" = 3 ] && [ -z "$(ls -A "$TMPDIR")" ]; then echo "PASS VirtualBox installer: result is reported and nothing is left behind"; else echo "FAIL VirtualBox installer cleanup (rc=$rc): $(ls -A "$TMPDIR")"; fi
