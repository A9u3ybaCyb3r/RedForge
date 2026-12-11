#!/usr/bin/env bash
# Network check: re-download every dl/gh pin and compare its sha256 with the pin.
# `redforge pins check` only proves a URL answers; this proves the bytes are unchanged.
set -u
cd "$(dirname "$0")/.." || exit 2
P="${REDFORGE_PINS:-redforge.pins}"; rc=0; n=0
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
while read -r t a b c d _; do
  case "$t" in dl) url="$b"; want="$c" ;; gh) url="$c"; want="$d" ;; *) continue ;; esac
  n=$((n+1))
  if ! curl -fsSL --retry 3 --retry-delay 2 -o "$tmp/f" "$url"; then echo "FAIL (download): $url"; rc=1; continue; fi
  got="$(sha256sum "$tmp/f" | cut -d' ' -f1)"
  [ "$got" = "$want" ] || { echo "FAIL (sha256 changed): $url"; echo "   pinned   $want"; echo "   received $got"; rc=1; }
done < "$P"
[ $rc -eq 0 ] && echo "pins-verify: all $n pinned downloads match"
exit $rc
