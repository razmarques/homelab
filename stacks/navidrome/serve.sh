#!/usr/bin/env bash
# Expose Navidrome on the tailnet over HTTPS using Tailscale Serve.
# Safe to re-run (it replaces the same Serve entry).
set -euo pipefail

cd "$(dirname "$0")"
set -a; . ./.env; set +a

# Backend is plain http:// on purpose: Tailscale terminates TLS itself.
sudo tailscale serve --bg --https="${TS_HTTPS_PORT:-4533}" "http://127.0.0.1:${NAVIDROME_PORT:-4533}"

sudo tailscale serve status
