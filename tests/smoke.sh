#!/usr/bin/env bash
# n8n-manager smoke tests — run after changing the script:
#
#   tests/smoke.sh            all tests (about 3–5 minutes)
#   tests/smoke.sh --quick    only the tests that don't start n8n (seconds)
#   SMOKE_ENGINE=docker tests/smoke.sh    test with Docker instead of Podman (default: podman)
#
# Safe for a live install: everything runs on a throwaway copy of the script with
# its own container (n8n-smoke), port (5695), folder and timer names. Your n8n,
# its data and its timers are never touched. Needs the n8n image already
# downloaded (it uses the version your install pins). Cleans up after itself.
set -uo pipefail

SRC="$(readlink -f -- "$(dirname -- "${BASH_SOURCE[0]}")/../n8n-manager")"
[[ -x "$SRC" ]] || { echo "n8n-manager not found next to tests/" >&2; exit 1; }
ENG="${SMOKE_ENGINE:-podman}"
[[ "$ENG" == podman || "$ENG" == docker ]] || { echo "SMOKE_ENGINE must be podman or docker (got '$ENG')" >&2; exit 1; }
command -v "$ENG" >/dev/null || { echo "$ENG is not installed" >&2; exit 1; }
# Podman runs rootless in a user namespace: files it creates need 'podman unshare' to touch.
if [[ "$ENG" == podman ]]; then UNSHARE=(podman unshare); else UNSHARE=(); fi
QUICK=false; [[ "${1:-}" == --quick ]] && QUICK=true

T="$(mktemp -d "${TMPDIR:-/tmp}/n8n-manager-smoke.XXXXXX")"
export N8N_MANAGER_CONTAINER=n8n-smoke NO_COLOR=1
export N8N_MANAGER_HOMES_FILE="$T/homes"   # the test must not add itself to the real list of n8n-manager folders
M="$T/nm/n8n-manager"
PASS=0; FAIL=0; FAILED=()

cleanup() {
  "$ENG" rm -f n8n-smoke >/dev/null 2>&1
  local u; for u in diskcheck backup; do
    systemctl --user disable --now "n8n-manager-n8n-smoke-$u.timer" >/dev/null 2>&1
    rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/n8n-manager-n8n-smoke-$u".{service,timer}
  done
  systemctl --user daemon-reload >/dev/null 2>&1
  "${UNSHARE[@]}" rm -rf "$T" 2>/dev/null || rm -rf "$T"
}
trap cleanup EXIT

ok()   { PASS=$((PASS + 1)); printf '  \e[32m✔\e[0m %s\n' "$1"; }
bad()  { FAIL=$((FAIL + 1)); FAILED+=("$1"); printf '  \e[31m✘ %s\e[0m\n' "$1"; [[ -z "${2:-}" ]] || printf '%s\n' "$2" | head -8 | sed 's/^/      /'; }
check() {   # check "name" expected-exit-code command…  (output kept in $OUT)
  local name="$1" want="$2"; shift 2
  OUT="$("$@" </dev/null 2>&1)"; local rc=$?
  if [[ "$rc" == "$want" ]] && ! grep -q 'Unexpected error' <<< "$OUT"; then ok "$name"; else bad "$name (exit $rc, wanted $want)" "$OUT"; fi
}
has() {     # has "name" "text that must appear in $OUT"
  if grep -qF -- "$2" <<< "$OUT"; then ok "$1"; else bad "$1 — missing: $2" "$OUT"; fi
}
hasnt() { if grep -qF -- "$2" <<< "$OUT"; then bad "$1 — should not contain: $2" "$OUT"; else ok "$1"; fi; }

echo "n8n-manager smoke tests ($(sed -n 's/^readonly MANAGER_VERSION="\(.*\)".*/\1/p' "$SRC")) — workspace $T"

# Throwaway install
mkdir -p "$T/nm/config" "$T/bin"; cp "$SRC" "$M"
VER="$(sed -n 's/^N8N_VERSION=//p' "$(dirname "$SRC")/config/n8n-manager.env" 2>/dev/null)"
[[ "$VER" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || VER="$("$ENG" images --format '{{.Tag}}' docker.n8n.io/n8nio/n8n | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1)"
printf 'ENGINE=%s\nN8N_VERSION=%s\nPORT=5695\nDISK_ALERT_PERCENT=0\n' "$ENG" "$VER" > "$T/nm/config/n8n-manager.env"

echo "Basics"
check "syntax (bash -n)" 0 bash -n "$M"
check "--version" 0 "$M" --version; has "--version prints the version" "n8n-manager "
check "help" 0 "$M" help; has "help lists commands" "Run n8n"
check "help <command>" 0 "$M" help backup
check "<command> --help" 0 "$M" backup --help; has "--help shows that command" "n8n-manager backup"
check "commands" 0 "$M" commands
check "unknown command fails" 1 "$M" stauts; has "typo gets a suggestion" "Did you mean"
check "set (show)" 0 "$M" set
check "invalid setting value refused" 1 "$M" set port abc
check "completion script is valid bash" 0 bash -c "bash -n <(\"$M\" completion bash)"
check "history (empty)" 0 "$M" history
check "help engine" 0 "$M" help engine; has "help engine lists the actions" "engine install"
check "engine (status)" 0 "$M" engine; has "engine shows both software" "Podman"; has "engine shows Docker" "Docker"
has "engine shows whether an update exists" "Update"
check "engine bad action refused" 1 "$M" engine frobnicate
check "engine bad software refused" 1 "$M" engine uninstall foo
check "engine update needs a terminal or --yes" 1 "$M" engine update "$ENG" </dev/null; has "engine update says why" "terminal"
# With both engines installed and nothing saying which one, setup must ask (or refuse with a recommendation), never guess
if command -v podman >/dev/null && command -v docker >/dev/null; then
  mkdir -p "$T/both"; cp "$SRC" "$T/both/n8n-manager"
  check "both engines, no choice given: refuses instead of guessing" 1 env N8N_MANAGER_HOMES_FILE="$T/both/homes" N8N_MANAGER_CONTAINER=n8n-smoke-both "$T/both/n8n-manager" setup --access=local --port=5697 --protocol=http --backup-schedule=off --yes
  has "refusal gives a recommendation" "Recommended:"; has "refusal changes nothing" "Nothing was changed"
fi
# A setup run exports a "fresh folder" marker to the `set` commands it runs; they must not mistake it for their own
# cancelled first setup and delete the settings file they just wrote (settings chosen in the wizard were lost that way).
check "set keeps its settings when a wizard marker is inherited" 0 env WIZ_FRESH_CONFIG=1 "$M" set backup-time 04:00 --yes
grep -q '^BACKUP_TIME=04:00' "$T/nm/config/n8n-manager.env" 2>/dev/null && ok "the setting was saved and the file kept" || bad "settings file was deleted or not written"

if [[ "$QUICK" == true ]]; then
  echo; echo "Passed $PASS, failed $FAIL"; (( FAIL == 0 )); exit
fi

echo "Running n8n (version $VER, container n8n-smoke, port 5695)"
check "start" 0 "$M" start; has "start reports running" "is running"
check "status" 0 "$M" status; has "status shows exposure" "not exposed"
check "engine uninstall refused while n8n runs on it" 1 "$M" engine uninstall "$ENG" --yes; has "refusal names the n8n" "runs on"; has "refusal changes nothing" "Nothing was changed"
check "engine still installed afterwards" 0 "$M" engine; has "engine lists the one n8n uses" "n8n-smoke"; has "engine says which port and state" ":5695 (running)"
c=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5695/healthz); [[ "$c" == 200 ]] && ok "n8n answers (healthz 200)" || bad "n8n answers (healthz $c)"
if [[ "$ENG" == podman ]]; then   # systemd scope placement is Podman-specific
cg="$(sed 's|.*/||' "/proc/$("$ENG" inspect n8n-smoke --format '{{.State.ConmonPid}}')/cgroup" 2>/dev/null)"
[[ "$cg" == run-*.scope ]] && ok "container runs in its own scope" || bad "container scope ($cg)"
fi
caps="$("$ENG" exec n8n-smoke sh -c 'grep CapEff /proc/1/status' 2>/dev/null | awk '{print $2}')"
[[ "$caps" == 0000000000000000 ]] && ok "no Linux capabilities inside" || bad "capabilities: $caps"

echo "Settings and variables"
check "set keep-days" 0 "$M" set keep-days 10
check "env set (two)" 0 "$M" env set N8N_METRICS=true N8N_SMTP_PASS=smoke-secret-1
[[ "$("$ENG" exec n8n-smoke printenv N8N_METRICS)" == true ]] && ok "variable reaches n8n" || bad "variable reaches n8n"
check "env list" 0 "$M" env; hasnt "secret is masked in env list" "smoke-secret-1"
check "env typo refused without terminal" 1 "$M" env set N8N_PAYLOAD_SIZE_MAXX 32; has "typo suggestion" "Did you mean"
check "managed variable refused" 1 "$M" env set N8N_HOST x; has "points to the setting" "set hostname"
check "blocked variable refused" 1 "$M" env set N8N_ENCRYPTION_KEY x
check "env show" 0 "$M" env show N8N_PAYLOAD_SIZE_MAX; has "env show gives default" "16"
check "env all search" 0 "$M" env all smtp; has "catalog lists SMTP" "N8N_SMTP_HOST"
check "env unset" 0 "$M" env unset N8N_METRICS

echo "Network access"
check "access lan refused without --yes" 0 "$M" access lan; has "nothing changed" "Nothing changed"
check "access lan --yes" 0 "$M" access lan --yes; has "report says exposed" "Exposed"
grep -qE '^(0\.0\.0\.0|\*):' <<< "$(ss -Hltn 'sport = :5695' | awk '{print $4}')" && ok "listening on all interfaces" || bad "listening on all interfaces"
check "access local" 0 "$M" access local; has "report says not exposed" "Not exposed"
L="$(ss -Hltnp 'sport = :5695' | awk '{print $4, $6}')"   # local address + process
if grep -qE '^(0\.0\.0\.0|\*|\[::\]):' <<< "$L"; then bad "still listening on all interfaces" "$L"; else ok "back to local only"; fi

echo "HTTPS, ports and public address"
if (( $(cat /proc/sys/net/ipv4/ip_unprivileged_port_start) > 443 )); then
  check "port 443 needs permission (no terminal)" 1 "$M" set port 443; has "explains the fix" "ip_unprivileged_port_start=443"
  grep -q '^PORT=5695$' "$T/nm/config/n8n-manager.env" && ok "port unchanged" || bad "port unchanged"
fi
check "public-url" 0 "$M" set public-url https://n8n-smoke.invalid; has "report checks the public address" "Public address"
E="$("$ENG" exec n8n-smoke env)"
grep -qx 'N8N_WEBHOOK_URL=https://n8n-smoke.invalid/' <<< "$E" && ok "webhooks use the public address" || bad "webhooks use the public address" "$(grep N8N_ <<< "$E")"
grep -qx 'N8N_PROXY_HOPS=1' <<< "$E" && ok "trusts one proxy hop" || bad "trusts one proxy hop"
grep -qx 'N8N_PORT=5678' <<< "$E" && ok "N8N_PORT set" || bad "N8N_PORT set"
check "public-url none" 0 "$M" set public-url none
grep -qx 'N8N_WEBHOOK_URL=http://.*:5695/' <<< "$("$ENG" exec n8n-smoke env)" && ok "back to the local address" || bad "back to the local address"
check "connectivity runs inside n8n" 0 "$M" connectivity nonexistent.invalid; has "explains a failure" "name not found"

echo "License and HTTPS address"
check "license" 0 "$M" license; has "license explains activation slots" "Activation slots"
check "license clear without a license" 0 "$M" license clear --yes; has "nothing to release" "nothing to release"
check "protocol https (no terminal)" 0 "$M" set protocol https; has "explains the port in the address" "always means port 443"
grep -q '^PORT=5695$' "$T/nm/config/n8n-manager.env" && ok "port kept without confirmation" || bad "port kept without confirmation"
has "explains the browser warning" "doesn't know your private CA"
check "protocol http without confirmation" 0 "$M" set protocol http; has "warns before going back to HTTP" "plain HTTP"
grep -q '^PROTOCOL=https$' "$T/nm/config/n8n-manager.env" && ok "stays on HTTPS without confirmation" || bad "stays on HTTPS without confirmation"
check "protocol http --yes" 0 "$M" set protocol http --yes
grep -q '^PROTOCOL=http$' "$T/nm/config/n8n-manager.env" && ok "back to HTTP when confirmed" || bad "back to HTTP when confirmed"

echo "Backups"
check "backup" 0 "$M" backup; has "backup saved" "Backup saved"
f="$(ls -t "$T"/nm/backups/*_manual.tar.gz | head -1)"
LIST="$(tar -tzf "$f")"   # (not piped into grep -q: with pipefail that fails at random)
grep -q '^\.n8n-manager-config/n8n-manager\.env$' <<< "$LIST" && ok "backup includes settings" || bad "backup includes settings"
grep -q 'ca\.key' <<< "$LIST" && bad "backup contains the CA key" || ok "backup excludes the CA key"
check "restore --yes" 0 "$M" restore "$f" --yes; has "restored" "Restored"

echo "Safety net (n8n is not left down)"
"${UNSHARE[@]}" dd if=/dev/urandom of="$T/nm/data/bigfile" bs=1M count=400 status=none 2>/dev/null
setsid "$M" backup >/dev/null 2>&1 & pid=$!
for _ in $(seq 1 60); do [[ "$("$ENG" inspect n8n-smoke --format '{{.State.Running}}')" == false ]] && break; sleep 0.5; done
sleep 1; kill -HUP -- "-$pid" 2>/dev/null; wait "$pid" 2>/dev/null
sleep 3
[[ "$("$ENG" inspect n8n-smoke --format '{{.State.Running}}')" == true ]] && ok "n8n restarted after the terminal closed mid-backup" || bad "n8n left stopped after an interrupted backup"
grep -q partial <<< "$(ls "$T"/nm/backups/)" && bad "half-written backup left behind" || ok "no half-written backup left"
"${UNSHARE[@]}" rm -f "$T/nm/data/bigfile"

echo "History"
check "history" 0 "$M" history 50; has "history records changes" "env set"; hasnt "history masks secrets" "smoke-secret-1"
has "history records the interruption" "failed (129)"

echo "Stop and uninstall"
check "stop" 0 "$M" stop
[[ "$("$ENG" inspect n8n-smoke --format '{{.State.Running}}')" == false ]] && ok "stop keeps it stopped" || bad "stop keeps it stopped"
check "uninstall --yes" 0 "$M" uninstall --yes
"$ENG" container inspect n8n-smoke >/dev/null 2>&1 && bad "container removed" || ok "container removed"

echo; echo "Passed $PASS, failed $FAIL"
(( FAIL == 0 )) || { printf '  failed: %s\n' "${FAILED[@]}"; exit 1; }
