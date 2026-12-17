#!/usr/bin/env bash
# Read-only checks for the Navidrome stack. Prints PASS/FAIL per check; changes nothing.
set -uo pipefail

cd "$(dirname "$0")"
set -a; . ./.env; set +a

port="${NAVIDROME_PORT:-4533}"
music="${MUSIC_DIR:-/mnt/music}"

fail=0
check() { # check "<description>" <command...>
  local desc=$1; shift
  if "$@" >/dev/null 2>&1; then echo "PASS  $desc"; else echo "FAIL  $desc"; fail=1; fi
}

# The non-empty check goes first: listing the folder triggers the automount.
check "music mount is non-empty"       bash -c "[ -n \"\$(ls -A '$music' 2>/dev/null)\" ]"
check "music mount is NFS"             findmnt -n -t nfs,nfs4 "$music"
check "data dir is NOT on NFS"         bash -c "! findmnt -n -T ./data -t nfs,nfs4"
check "container is running"           bash -c "[ \"\$(docker inspect -f '{{.State.Running}}' navidrome)\" = true ]"
check "container user can read the music" bash -c "docker exec navidrome ls -A /music | grep -q ."
check "answers on localhost"          curl -fsS -o /dev/null --retry 10 --retry-connrefused --retry-delay 2 "http://127.0.0.1:${port}/"
check "NOT listening on all interfaces" bash -c "! ss -ltn | grep -E '(0\\.0\\.0\\.0|\\*|\\[::\\]):${port}[[:space:]]'"
check "tailscale is up"                tailscale status
check "tailscale serve is configured"  bash -c "tailscale serve status | grep -q ${TS_HTTPS_PORT:-4533}"

exit $fail
