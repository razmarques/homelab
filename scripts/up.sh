#!/usr/bin/env bash
# Bring up every stack under stacks/ (each folder with a compose.yml): ./scripts/up.sh
# For each stack: docker compose up -d, then its serve.sh if it has one.
# Safe to re-run.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

for dir in "$root"/stacks/*/; do
  dir="${dir%/}"
  [ -f "$dir/compose.yml" ] || continue
  [ -f "$dir/.env" ] || { echo "missing $dir/.env (copy .env.example and edit it)" >&2; exit 1; }

  echo "==> $(basename "$dir")"
  mkdir -p "$dir/data"
  ( cd "$dir" && docker compose up -d )
  if [ -x "$dir/serve.sh" ]; then "$dir/serve.sh"; fi
done
