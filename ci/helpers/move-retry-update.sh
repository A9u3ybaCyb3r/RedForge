#!/bin/bash
# retry-failed, export/import and self-update, for real, in throw-away home folders with a fake
# sudo/pipx (nothing touches the system or the network). Usage: move.sh <path-to-redforge>
# shellcheck disable=SC2015,SC2088,SC2319
set -u
SRC="$(readlink -f "$1")"; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
t() { if [ "$1" = 0 ]; then echo "PASS $2"; else echo "FAIL $2 — $(tr '\n' '~' <<<"${3:-}" | cut -c1-900)"; fi; }
has() { grep -qE -- "$2" <<<"$OUT"; t $? "$1" "$OUT"; }
mkdir -p "$W/bin" "$W/a/.config/redforge" "$W/b/.config/redforge"
printf '#!/bin/sh\n[ "$1" = fuser ] && exit 1\nexit 0\n' > "$W/bin/sudo"
printf '#!/bin/sh\ncase "$1" in list) cat "$HOME/pipxdb" 2>/dev/null;; install) echo "certipy-ad 5.0" >> "$HOME/pipxdb";; esac\nexit 0\n' > "$W/bin/pipx"
chmod +x "$W"/bin/*
H="$W/a"; RF="$SRC"
rf() { HOME="$H" XDG_CONFIG_HOME="$H/.config" GOPATH="$H/go" PATH="$W/bin:$PATH" NO_TUI=1 bash "$RF" --no-color "$@" </dev/null 2>&1; }
C() { echo "$H/.config/redforge"; }

# ── retry ──
rf add-tool --name Good --cmd 'touch ~/good' --check '~/good' --category web --yes >/dev/null
rf add-tool --name Flaky --cmd 'test -e ~/net && touch ~/flaky' --check '~/flaky' --category web --yes >/dev/null
printf 'good\nflaky\ncertipy_ad\n' > "$(C)/toolset.conf"
OUT="$(rf my-toolset)"; has "retry: a pipx tool that installed counts as installed, not failed" 'Installed: +2'
has "retry: the summary names retry-failed" 'retry-failed'
[ "$(cat "$(C)/pending.list")" = flaky ]; t $? "retry: only the failed tool is remembered" "$(cat "$(C)/pending.list" 2>&1)"
OUT="$(rf doctor)"; has "retry: doctor mentions unfinished installs" 'Unfinished +1 tool'
OUT="$(rf --dry-run retry-failed)"; [ -s "$(C)/pending.list" ]; t $? "retry: dry-run forgets nothing" "$OUT"
OUT="$(rf retry-failed list)"; has "retry: list shows it" 'Flaky'
touch "$H/net"; OUT="$(rf retry-failed)"; [ -e "$H/flaky" ] && [ ! -e "$(C)/pending.list" ]; t $? "retry-failed installs it and clears the list" "$OUT"
OUT="$(rf retry-failed)"; has "retry: nothing left" 'Nothing to retry'
rf add-tool --name Slow --cmd 'touch ~/started; sleep 20' --check '~/slow' --category web --yes >/dev/null
rm -f "$H/flaky"; printf 'slow\nflaky\n' > "$(C)/toolset.conf"
HOME="$H" XDG_CONFIG_HOME="$H/.config" PATH="$W/bin:$PATH" NO_TUI=1 bash "$RF" my-toolset </dev/null >/dev/null 2>&1 & p=$!
for _ in $(seq 100); do [ -e "$H/started" ] && break; sleep 0.2; done
kill -TERM $p; wait $p 2>/dev/null
[ "$(sort "$(C)/pending.list" | tr '\n' ' ')" = "flaky slow " ]; t $? "retry: an interrupted run remembers everything that was left" "$(cat "$(C)/pending.list" 2>&1)"
rf retry-failed clear >/dev/null; [ ! -e "$(C)/pending.list" ]; t $? "retry-failed clear forgets them"
rf custom remove slow >/dev/null

# ── export / import ──
printf 'good\nflaky\ncertipy_ad\n' > "$(C)/toolset.conf"
printf 'STYLE="hud"\nTHEME="matrix"\nSTARSHIP="redforge"\nEXTRAS="helpers"\n' > "$(C)/shell.conf"
OUT="$(rf export "$W/x.tar.gz")"; [ "$(stat -c %a "$W/x.tar.gz" 2>&1)" = 600 ]; t $? "export writes a private file" "$OUT"
! tar -tvzf "$W/x.tar.gz" | grep -q "$(id -un)"; t $? "export doesn't contain your username"
OUT="$(rf export "$W/x.tar.gz")"; has "export doesn't overwrite a file by itself" 'already exists'
H="$W/b"
OUT="$(rf import "$W/x.tar.gz")"; has "import without a terminal needs --yes" 're-run with --yes'
OUT="$(rf --dry-run import "$W/x.tar.gz")"; has "import shows the exact custom commands first" 'test -e ~/net && touch'
[ -z "$(ls -A "$(C)")" ]; t $? "import: asking and dry-run change nothing" "$(ls -A "$(C)")"
OUT="$(rf --yes import "$W/x.tar.gz")"
has "import reports what came over" 'Imported: 2 custom tool.*toolset.*shell'
diff <(grep -v '^#' "$W/a/.config/redforge/custom-tools.conf" | grep .) <(grep -v '^#' "$(C)/custom-tools.conf" | grep .) >/dev/null; t $? "import: custom tools are identical" "$(cat "$(C)/custom-tools.conf")"
grep -q '^flaky' "$(C)/toolset.conf" && grep -qx 'STYLE="hud"' "$(C)/shell.conf"; t $? "import: toolset and shell settings came over"
grep -qx good "$(C)/pending.list" && [ ! -e "$H/good" ]; t $? "import: missing tools are queued, not installed unasked" "$OUT"
sed -i 's|^install = touch ~/good|install = touch ~/mine|' "$(C)/custom-tools.conf"
OUT="$(rf --yes import "$W/x.tar.gz")"; grep -q 'touch ~/mine' "$(C)/custom-tools.conf"; t $? "import keeps your own version of a tool" "$OUT"
echo hi > "$W/n"; tar -C "$W" -czf "$W/bad.tar.gz" n; OUT="$(rf --yes import "$W/bad.tar.gz")"; has "import rejects other archives" "isn't a RedForge export"
mkdir "$W/ev"; printf 'redforge-export 1\n' > "$W/ev/manifest"; echo pwn > "$W/ev/p"; tar -C "$W/ev" -P --transform 's|^p$|../../../pwned|' -czf "$W/ev.tar.gz" ./manifest p 2>/dev/null
rf --yes import "$W/ev.tar.gz" >/dev/null; [ -z "$(find "$W" /tmp -maxdepth 1 -name pwned 2>/dev/null)" ]; t $? "import never writes to a path from the archive"

# ── self-update, downloaded copy ──
mkrel() { # dir version
  mkdir -p "$1/assets"; sed "s/^VERSION=.*/VERSION=\"$2\"/" "$SRC" > "$1/redforge"; cp "$(dirname "$SRC")/redforge.pins" "$1/"; echo "$2" > "$1/assets/x"; }
mkrel "$W/inst" 1.0.0; mkrel "$W/up/RedForge-main" 1.1.0; chmod +x "$W/inst/redforge"
pack() { tar -C "$W/up" -czf "$W/up.tgz" RedForge-main; }; pack
RF="$W/inst/redforge"; export REDFORGE_UPDATE_URL="file://$W/up.tgz"
OUT="$(rf self-update --check)"; has "self-update --check shows the new version" 'v1\.0\.0 → v1\.1\.0'
OUT="$(rf self-update)"; has "self-update without a terminal needs --yes" 're-run with --yes'
grep -q '^VERSION="1.0.0"' "$RF"; t $? "self-update: checking changes nothing"
OUT="$(rf --yes self-update)"; [ "$(rf --version)" = "RedForge v1.1.0" ] && [ -x "$RF" ]; t $? "self-update installs the new version" "$OUT"
grep -q '^VERSION="1.0.0"' "$(C)"/backup-v1.0.0-*/redforge; t $? "self-update keeps a backup"
OUT="$(rf --yes self-update)"; has "self-update: then it's up to date" 'up to date'
mkrel "$W/up/RedForge-main" 1.0.5; pack; OUT="$(rf --yes self-update)"; has "self-update never goes back a version" 'newer than the one on GitHub'
mkrel "$W/up/RedForge-main" 2.0.0; echo 'if then (' >> "$W/up/RedForge-main/redforge"; pack; OUT="$(rf --yes self-update)"; has "self-update refuses a broken download" "doesn't look like a working"
export REDFORGE_UPDATE_URL="file://$W/nope.tgz"; rf --yes self-update >/dev/null; [ "$(rf --version)" = "RedForge v1.1.0" ]; t $? "self-update: a failed download changes nothing"

# ── self-update, git clone ──
if command -v git >/dev/null 2>&1; then
  export GIT_CONFIG_GLOBAL="$W/gitconfig"; git config --global user.name t; git config --global user.email t@example.invalid; git config --global init.defaultBranch main; git config --global --add safe.directory '*'
  mkrel "$W/origin" 1.0.0; G() { git -C "$W/origin" "$@" >/dev/null 2>&1; }; G init; G add -A; G commit -m one
  git clone -q "$W/origin" "$W/clone" 2>/dev/null; RF="$W/clone/redforge"
  mkrel "$W/origin" 1.2.0; G commit -am "Release two"
  OUT="$(rf self-update --check)"; has "self-update in a git clone lists the new commits" 'Release two'
  echo '# mine' >> "$RF"; OUT="$(rf --yes self-update)"; has "self-update never touches your edits" 'You have changed files'
  git -C "$W/clone" checkout -q -- .; rf --yes self-update >/dev/null; OUT="$(rf --version)"; has "self-update fast-forwards a clean clone" 'v1\.2\.0'
fi
