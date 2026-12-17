#!/usr/bin/env bash
# One-time host setup: ./scripts/setup-host.sh <nas-address>:<music-export-path>
#   e.g. ./scripts/setup-host.sh nas.local:/volume1/Music
#        (the address is the NFS server's IP or hostname; list the exports with: showmount -e <nas-address>)
#
# Installs Docker Engine + Compose plugin, nfs-common and Tailscale (Debian apt
# repositories), logs in to Tailscale, and sets up the read-only NFS music mount.
# Run it as your normal user, not as root: it calls sudo where needed.
# Safe to re-run: every step is skipped if it is already done.
# If anything fails it stops; it does not try workarounds.
set -euo pipefail

nfs_source="${1:?usage: $0 <nas-address>:<music-export-path>   (e.g. nas.local:/volume1/Music; list exports with: showmount -e <nas-address>)}"
case "$nfs_source" in
  ?*:/*) ;;
  *) echo "ERROR: expected <nas-address>:<export-path>, got: ${nfs_source}" >&2; exit 1 ;;
esac
nas_ip="${nfs_source%%:*}"        # the NFS server (IP or hostname)
export_path="${nfs_source#*:}"    # the exported path on the NAS
mount_point="/mnt/music"

say() { printf '\n==> %s\n' "$*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -ne 0 ] || die "run as your normal user, not root (the script uses sudo itself)"
command -v sudo >/dev/null || die "sudo is required"
sudo -v || die "sudo did not work"

. /etc/os-release
case "${ID:-}" in debian|raspbian) ;; *) die "expected Debian or Raspberry Pi OS, found: ${PRETTY_NAME:-unknown}" ;; esac
codename="${VERSION_CODENAME:?no VERSION_CODENAME in /etc/os-release}"
echo "Detected: ${PRETTY_NAME} ($(dpkg --print-architecture))"

relogin=0
apt_updated=0
apt_update_once() { if [ "$apt_updated" -eq 0 ]; then sudo apt-get update; apt_updated=1; fi; }

# ---------------------------------------------------------------- Docker
say "Docker Engine and Compose plugin"
if command -v docker >/dev/null 2>&1; then
  if docker compose version >/dev/null 2>&1 || sudo docker compose version >/dev/null 2>&1; then
    echo "already installed, skipping"
  else
    die "docker is installed but the Compose plugin is not. Not changing an existing Docker install: fix it by hand, then re-run."
  fi
else
  if dpkg -s docker.io >/dev/null 2>&1; then
    die "the Debian docker.io package is installed. Refusing to replace it: remove or migrate it by hand, then re-run."
  fi
  sudo apt-get update
  apt_updated=1
  sudo apt-get install -y ca-certificates curl
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc
  sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: ${codename}
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
  sudo apt-get update
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

if ! id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
  sudo usermod -aG docker "$USER"
  relogin=1
  echo "added $USER to the docker group"
fi

# ---------------------------------------------------------------- NFS client
say "NFS client (nfs-common)"
if dpkg -s nfs-common >/dev/null 2>&1; then
  echo "already installed, skipping"
else
  apt_update_once
  sudo apt-get install -y nfs-common
fi

# ---------------------------------------------------------------- Tailscale
say "Tailscale"
if command -v tailscale >/dev/null 2>&1; then
  echo "already installed, skipping install"
else
  sudo install -m 0755 -d /usr/share/keyrings
  curl -fsSL "https://pkgs.tailscale.com/stable/debian/${codename}.noarmor.gpg" | sudo tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null
  curl -fsSL "https://pkgs.tailscale.com/stable/debian/${codename}.tailscale-keyring.list" | sudo tee /etc/apt/sources.list.d/tailscale.list >/dev/null
  sudo apt-get update
  apt_updated=1
  sudo apt-get install -y tailscale
fi

if tailscale status >/dev/null 2>&1; then
  echo "already logged in to the tailnet, skipping login"
else
  echo "Logging in. Open the URL printed below in a browser on ANOTHER device (laptop or phone)"
  echo "and approve this machine. The script continues by itself once you have."
  sudo tailscale up
fi
echo "Reminder: HTTPS certificates and MagicDNS must be enabled for the tailnet (admin console > DNS)."

# ---------------------------------------------------------------- Music mount
say "Music mount: ${nas_ip}:${export_path} -> ${mount_point} (read-only)"
exports="$(showmount -e "$nas_ip" 2>&1)" || die "showmount failed for ${nas_ip}:
${exports}
Is the NAS up and is NFS enabled? (If it only offers NFSv4, showmount can fail: check the path on the NAS.)"
if ! printf '%s\n' "$exports" | awk -v p="$export_path" 'NR>1 && $1==p {found=1} END{exit !found}'; then
  die "${export_path} is not exported by ${nas_ip}. Exports found:
${exports}"
fi

sudo mkdir -p "$mount_point"
if grep -Eq "[[:space:]]${mount_point}[[:space:]]" /etc/fstab; then
  echo "/etc/fstab already has an entry for ${mount_point}, leaving it as it is"
else
  sudo cp /etc/fstab /etc/fstab.bak
  echo "${nas_ip}:${export_path}  ${mount_point}  nfs  ro,soft,timeo=100,retrans=3,_netdev,nofail,x-systemd.automount,x-systemd.mount-timeout=30  0  0" | sudo tee -a /etc/fstab >/dev/null
  echo "added the entry to /etc/fstab (backup: /etc/fstab.bak)"
fi
sudo systemctl daemon-reload
sudo systemctl start mnt-music.automount

if [ -n "$(ls -A "$mount_point" 2>&1 | head -n 1)" ] && ls -A "$mount_point" >/dev/null 2>&1; then
  echo "OK: ${mount_point} lists:"
  ls -A "$mount_point" | head -n 5
else
  die "${mount_point} is empty or not readable. The NAS export must allow this machine's IP and the files must be readable by your user ($(id -u):$(id -g)). Fix it on the NAS, then re-run."
fi

# ---------------------------------------------------------------- Done
say "Host setup finished"
if [ "$relogin" -eq 1 ]; then
  echo "You were added to the docker group: log out and back in (or run 'newgrp docker') before running ./scripts/up.sh"
fi
echo "Next: create stacks/<name>/.env from .env.example, then ./scripts/up.sh and ./scripts/verify.sh"
