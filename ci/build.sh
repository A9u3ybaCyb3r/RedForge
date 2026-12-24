#!/bin/bash
# Builds the single-file `redforge` from src/*.sh (joined in name order).
#   ci/build.sh           write ./redforge
#   ci/build.sh --check   only say whether ./redforge matches src/ (used by the tests)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
export LC_ALL=C   # fixed file order everywhere
if [ "${1:-}" = --check ]; then
  cat src/*.sh | cmp -s - redforge && { echo "build: redforge matches src/"; exit 0; }
  echo "build: redforge differs from src/ — edit src/*.sh, then run ci/build.sh"; cat src/*.sh | diff - redforge | head -10 || true; exit 1
fi
tmp="$(mktemp ./.redforge.XXXXXX)"; trap 'rm -f "$tmp"' EXIT
cat src/*.sh > "$tmp"
bash -n "$tmp"
chmod 755 "$tmp"; mv -f "$tmp" redforge
echo "build: redforge written ($(wc -l < redforge) lines from $(find src -name '*.sh' | wc -l) files)"
