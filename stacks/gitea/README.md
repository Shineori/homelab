# Gitea stack (ShiNAS)

Docs: [`docs/services/gitea.md`](../../docs/services/gitea.md)

Source on the server: `~/docker/gitea` (ShiNAS)

Files here (copied by `scripts/collect-stacks.sh`):
- `docker-compose.yml` (private Git server, LAN + Tailscale only)

`config/app.ini` holds Gitea's secret keys, so it stays on the server. `data/` holds the repos and the database, and is backed up nightly instead.
