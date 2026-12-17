# Navidrome

Music server (Subsonic/OpenSubsonic API). Reads the music library from the NAS over a read-only NFS mount and keeps its SQLite database on the host's local disk.

| Piece | Choice | Why |
|---|---|---|
| Music | NFS, read-only, `/mnt/music` | Bulk storage only; Navidrome never writes to the library |
| Database and cache | `./data` on the host | SQLite must not live on NFS (hard constraint) |
| Network | Container bound to `127.0.0.1` | Nothing on the LAN can reach it directly |
| Remote access | Tailscale Serve, HTTPS on `TS_HTTPS_PORT` | Tailscale terminates TLS; iOS clients need HTTPS |
| Scans | `ND_SCANSCHEDULE=1h` | File watching does not see changes on NFS, so new rips appear on the next scan |

## Deploy

Host setup (Docker, Tailscale, the music mount) is in the root README. Then:

```bash
cd stacks/navidrome
cp .env.example .env        # set PUID/PGID from `id -u` / `id -g`
cd ../..
./scripts/up.sh
./scripts/verify.sh
```

Open `https://<pi-name>.<tailnet-name>.ts.net:<TS_HTTPS_PORT>` (see `sudo tailscale serve status` for the exact URL) and **create the admin account immediately** (the first user becomes admin). Add one user per person so playlists and play counts stay separate.

## Operate

| Task | Command (from `stacks/navidrome`) |
|---|---|
| Logs | `docker compose logs -f navidrome` |
| Update | change the image tag in `compose.yml`, commit, then follow "Making changes" in the root README |
| Apply compose/.env changes | `docker compose up -d` (or `./scripts/up.sh` from the repo root) |
| Serve status | `sudo tailscale serve status` |
| Remove the tailnet entry | `sudo tailscale serve --https=<TS_HTTPS_PORT> off` |

## After the first successful run

Replace `latest` in the `image:` line of `compose.yml` with the version you are running, and commit. The running version is shown in the Navidrome web UI and in `docker compose logs navidrome`.

## Notes

- **Tags:** Navidrome builds the library from file tags only. Tag rips consistently (MusicBrainz Picard) and use `Artist/Album/` folders.
- **Clients:** any Subsonic-compatible app, pointed at the Serve URL. The device must be on the tailnet.
- **Empty library after a reboot:** means `/mnt/music` was not mounted. See "Design choices" in the root README.
