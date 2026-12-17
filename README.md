# homelab

Docker Compose stacks for a self-hosted homelab on one Debian-based machine, reachable only over [Tailscale](https://tailscale.com). It ships with one stack: [Navidrome](stacks/navidrome), a music server.

```
stacks/<service>/       compose.yml, .env.example, README.md, optional serve.sh and verify.sh
scripts/setup-host.sh   one-time host setup (Docker, NFS client, Tailscale, music mount)
scripts/up.sh           deploy every stack
scripts/verify.sh       run every stack's checks
```

## Setup

You need a Debian or Raspberry Pi OS machine with `sudo`, a Tailscale account with **HTTPS certificates and MagicDNS enabled**, and an NFS share for media. The share must be exported read-only to the host, and its files readable by the container user (`PUID:PGID`).

```bash
git clone <repo-url> ~/homelab && cd ~/homelab
./scripts/setup-host.sh <nas-address>:<export-path>      # e.g. nas.local:/volume1/Music
cp stacks/navidrome/.env.example stacks/navidrome/.env   # set PUID/PGID from `id -u` / `id -g`
./scripts/up.sh
./scripts/verify.sh                                      # every check should PASS
```

- `setup-host.sh` can be re-run and stops at the first error. On a headless host, Tailscale login prints a URL to open on another device. If it adds you to the `docker` group, log out and back in.
- Open the URL from `sudo tailscale serve status` and **create the Navidrome admin account straight away**: the first user becomes admin.
- Moving to another machine: run the setup there, copy each stack's `.env` and `data/`, then `./scripts/up.sh`.

## Making changes

The repo is the source of truth; never edit files on the host.

1. Edit and commit on your laptop, then push.
2. On the host: `git pull && ./scripts/up.sh && ./scripts/verify.sh`.
3. If a check fails: `git revert`, push, pull, redeploy.

`.env` and `data/` are not in Git. To update an image, change its tag in `compose.yml` and put the old and new version in the commit message. Pin the version after a stack first works.

**Adding a stack:** create `stacks/<name>/` with `compose.yml`, `.env.example` and `README.md` (copy Navidrome's), add its HTTPS port to the table below, then deploy as above. `up.sh` deploys every folder under `stacks/` that has a `compose.yml`.

| Tailscale HTTPS port | Stack |
|---|---|
| 4533 | navidrome |

A host allows one Serve target per HTTPS port, so keep this table current.

## Design choices

- **Compose, one folder per stack.** Simple, and each service can be added or removed alone. The cost is no orchestration.
- **Containers bind to `127.0.0.1`; Tailscale Serve publishes them over HTTPS.** Nothing is reachable from the LAN or internet, and phone clients get TLS. Tailscale runs on the host, not in a container: with rootless Podman it could not reach the containers. The cost is that every device must be on the tailnet.
- **Databases on local disk, NFS only for bulk media, read-only.** SQLite is unsafe over NFS, and a compromised service can't damage the library.
- **The music mount uses `x-systemd.automount`.** It mounts on first use, so a NAS outage can't block boot or Docker. If the NAS is down, the container fails to start instead of seeing an empty library. Docker doesn't retry a failed start, so run `./scripts/up.sh` once the NAS is back.
- **Image versions are pinned in Git**, so a rebuild gives the same result. Updates are deliberate commits.
- **No CI, runner or Ansible.** The process is manual and the setup is one idempotent script. A self-hosted runner on a home network is a risk, especially on a public repo. Revisit when there are many stacks or hosts.

## License

[MIT](LICENSE)
