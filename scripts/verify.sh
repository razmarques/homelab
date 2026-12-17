#!/usr/bin/env bash
# Run every stack's verify.sh: ./scripts/verify.sh
# Read-only. Exits non-zero if any check fails.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

fail=0
for dir in "$root"/stacks/*/; do
  dir="${dir%/}"
  [ -f "$dir/compose.yml" ] || continue
  echo "==> $(basename "$dir")"
  if [ -x "$dir/verify.sh" ]; then
    "$dir/verify.sh" || fail=1
  else
    echo "SKIP  no verify.sh"
  fi
done

exit $fail
