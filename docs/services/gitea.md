# Gitea

> My own private Git server with a GitHub-style web UI, running on the NAS next to my backups

| | |
|---|---|
| **Host** | ShiNAS |
| **Category** | Apps |
| **Status** | 🟢 running |
| **Exposed?** | LAN and Tailscale only. Web UI on port `3030`, git over SSH on port `2222`. Never published through Cloudflare. |
| **Version** | Gitea `28.4.0` (official rootless image), pinned by tag |

Compose file: [`stacks/gitea/`](https://github.com/shineori/homelab/tree/main/stacks/gitea)
Upstream: [go-gitea/gitea](https://github.com/go-gitea/gitea)

## Why I run it

I wanted a place for my code and configs that doesn't depend on a third party, with the same push, pull and web UI flow I already use on GitHub. GitHub stays the home of all my repos, public and private. Gitea keeps a private mirror of every one of them, so if my GitHub account ever disappears, all my code is still at home. It's also where anything I'd rather never put online can live.

It's also a hands-on way to learn how a Git forge works under the hood: SSH key auth, a web app that lives in one config file, and how to back up a live database safely.

Running it on the NAS means every repo lands in the nightly encrypted backup and the off-site copy without any extra work.

## Architecture

```mermaid
flowchart LR
    pc([Windows PC]) -- "git over SSH<br/>port 2222, key only" --> g[Gitea<br/>rootless container<br/>ShiNAS]
    pc -- "web UI, port 3030<br/>sign-in required" --> g
    ts([Laptop / phone<br/>over Tailscale]) --> g
    gh([GitHub<br/>home of my repos]) -- "pull mirror every 8h<br/>read-only token" --> g
    g --> d[(data/<br/>repos, LFS, avatars,<br/>SQLite database)]
    g --> c[(config/app.ini<br/>mode 600)]
    b([Nightly backup]) -- "SQLite online backup<br/>+ integrity check" --> d
    b -- "app.ini + compose" --> c
    b --> r[(Encrypted restic repo<br/>second disk)]
    r --> o([Copy 3: Windows PC + iCloud])
```

| Piece | Job |
|---|---|
| `gitea` | The web UI, the API and Gitea's own built-in SSH server for git |
| `data/` (`/var/lib/gitea`) | Repositories, LFS objects, avatars and the SQLite database |
| `config/` (`/etc/gitea`) | `app.ini`, the real source of truth for every setting, including Gitea's secret keys |

| Design choice | Why |
|---|---|
| On ShiNAS | Repos live right next to the backups. Gitea with SQLite is light, so it fits even though the NAS is short on RAM |
| SQLite, not Postgres | One user, small database, and `free -h` showed the NAS already using swap. A second database container wasn't worth the RAM, and SQLite is easy to snapshot |
| Host port `3030` for the web UI | Ports `3000` to `3010` were already taken by another app |
| Gitea's built-in SSH server on `2222` | The host's own SSH stays on `22`, key-only, and is only for me. The `git` user in clone URLs belongs to Gitea, not to Linux |
| GitHub stays home, Gitea mirrors (added 2026-12-06) | Recruiters and my LinkedIn point at GitHub, and my docs site and secret scan run on GitHub Actions. Gitea pulls a private copy of every repo every 8 hours, so the NAS never has to face the internet |
| Not public through Cloudflare | I looked at exposing Gitea through my tunnel to share projects. It would put a login page on the internet and extra load on a RAM-tight NAS, for something GitHub already does well |

## Security decisions

| Decision | Why |
|---|---|
| LAN and Tailscale only, never Cloudflare | My private code has no reason to have a public address. Ports are bound to the NAS's LAN IP and its Tailscale IP, never `0.0.0.0` |
| No new firewall rules needed | The NAS firewall's allow-list already limits published ports to the LAN, Tailscale and Docker, so nothing new was opened |
| Rootless image, running as my own uid:gid | Nothing in the container runs as root |
| `cap_drop: [ALL]` and `no-new-privileges` | Gitea only binds ports above 1024, so it needs no Linux capabilities at all |
| Image pinned to an exact tag | Same as my other services: [Diun](diun.md) tells me about new versions and I update on purpose, after reading the release notes. Gitea's own update checker is off |
| `DISABLE_REGISTRATION = true` | Only the admin can create accounts |
| `REQUIRE_SIGNIN_VIEW = true` | Nothing is visible without logging in, not even repo names |
| `OFFLINE_MODE = true` | No calls to outside CDNs |
| `DISABLE_GRAVATAR = true`, `ENABLE_FEDERATED_AVATAR = false` | My email hash isn't sent to avatar services |
| OpenID sign-in and sign-up off | Fewer ways in that I'm not using |
| `DEFAULT_KEEP_EMAIL_PRIVATE = true` | Emails stay hidden on profiles by default |
| A real `SECRET_KEY` | The install left it empty, which makes Gitea fall back to a built-in key. I generated a random key straight into the file (`openssl rand -hex 32` inside `sed`), so it never showed on screen, before turning on anything it encrypts, like 2FA |
| `app.ini` is mode `600` | It holds Gitea's secret keys and tokens |
| SSH keys only for git | Only the `.pub` half of my key went into Gitea |
| Admin username isn't `admin` | One less thing for a guesser to get for free |
| 2FA (TOTP) on the admin account (added 2026-12-06) | A stolen password alone isn't enough to log in. The code lives in my password manager, and the one-time recovery code is kept outside it, in case the vault itself is down |
| Mirrors use a fine-grained GitHub token with Contents read-only | Gitea can read my repos to sync them, and nothing else. It can't push, delete or touch settings. Gitea stores it encrypted with its `SECRET_KEY` |
| A separate, short-lived Gitea API token for the mirror script | It only existed for one run and was deleted afterwards |
| The mirror script reads tokens with `Read-Host -AsSecureString` | They never show on screen, never land in PowerShell history, and the script file holds no secrets |

## Setup notes

1. **Check ports and RAM** on the NAS:
   ```bash
   ss -tlnp | grep -E ':(3000|3030|2222)\b'
   free -h
   ```
   `3000` to `3010` were taken, `3030` and `2222` were free, and the NAS was already using swap, so I went with SQLite.
2. **Create the folders** and the compose file in `~/docker/gitea`:
   ```bash
   mkdir -p ~/docker/gitea/{data,config}
   id    # uid:gid for the compose file
   docker compose config --quiet && docker compose up -d
   docker compose logs --since 2m
   ```
3. **Install page** at `http://<LAN_IP>:3030`: SQLite3 at `/var/lib/gitea/data/gitea.db`, SSH port `2222`, HTTP port `3000` (the container side), site URL `http://<LAN_IP>:3030/`, registration off, sign-in required to view, update checker off, emails hidden, and my own admin username.
4. **Finish `app.ini` by hand.** Gitea 28's install page doesn't show the domain, offline mode, Gravatar or OpenID settings, so with the app stopped I set:
   ```ini
   [server]
   DOMAIN       = <LAN_IP>
   SSH_DOMAIN   = <LAN_IP>
   OFFLINE_MODE = true

   [picture]
   DISABLE_GRAVATAR        = true
   ENABLE_FEDERATED_AVATAR = false

   [cron.update_checker]
   ENABLED = false

   [openid]
   ENABLE_OPENID_SIGNIN = false
   ENABLE_OPENID_SIGNUP = false
   ```
   Then filled the empty secret key without printing it, locked the file down and started Gitea again:
   ```bash
   sed -i "s/^SECRET_KEY = $/SECRET_KEY = $(openssl rand -hex 32)/" config/app.ini
   chmod 600 config/app.ini
   docker compose up -d
   ```
5. **SSH from the Windows PC.** I added my existing public key in Gitea (**Settings → SSH / GPG Keys**) and a shortcut in `~/.ssh/config`:
   ```
   Host shineogit
       HostName <LAN_IP>
       Port 2222
       User git
       IdentityFile ~/.ssh/id_ed25519
   ```
   `ssh -T shineogit` greets me by username, then `git clone shineogit:<user>/<repo>.git` works like GitHub.
6. **Backups.** I added Gitea to the NAS's nightly backup script (see [Backups](../infrastructure/backups.md)): a live SQLite snapshot with an integrity check, plus `app.ini` and the compose file, staged and backed up with the tag `gitea` together with `data/` (the live database files and logs are excluded). I checked the edit with `bash -n`, **read the diff before installing it**, kept a `.bak` copy and ran it once by hand: `gitea db snapshot: integrity ok`, then `== backup OK`.
7. **2FA.** In Gitea: **Settings → Security → Two-Factor Authentication → Enroll**. I pasted the secret key into the **Authenticator key (TOTP)** field of Gitea's item in my password manager, entered the 6-digit code to verify, saved the recovery code somewhere outside the vault, then logged out and back in to test it. Git over SSH isn't affected, because 2FA only guards the web login.
8. **Mirrors of my GitHub repos.**
   - On GitHub I made a fine-grained token: all repositories, **Contents: Read-only**, the longest expiry offered. It's saved in my password manager with its expiry date, because the mirrors stop syncing when it expires.
   - I mirrored one small repo by hand first (**+ → New Migration → GitHub**, with **This repository will be a mirror** and **Make repository private** ticked) to see every screen.
   - For the rest I made a temporary Gitea API token (**Settings → Applications**, `repository` read + write) and ran [`scripts/gitea-mirror.ps1`](https://github.com/shineori/homelab/blob/main/scripts/gitea-mirror.ps1), which calls `POST /api/v1/repos/migrate` once per repo. Every repo came back `OK`, so all of my GitHub repos now have a private mirror. Then I deleted the temporary token.
   - New GitHub repos aren't mirrored on their own: I add the name to the script and run it again. Repos that already exist come back as `409 Conflict` and are skipped.

## Troubleshooting log

| Symptom | Cause | Fix |
|---|---|---|
| Ports `3000` and `3001` already listening | Another app publishes `3000` to `3006` and `3008` to `3010` | Mapped Gitea's web UI to host port `3030` |
| The install page had no domain, offline mode, Gravatar or OpenID fields | Gitea 28's install page shows fewer options than older guides | Set them in `app.ini` after install, with Gitea stopped |
| `SSH_DOMAIN = localhost` after install | No domain field on the install page | Set `DOMAIN` and `SSH_DOMAIN` to the NAS's IP |
| `SECRET_KEY =` was empty | The install didn't generate one | Generated one straight into the file with `sed` + `openssl rand -hex 32` |
| `docker compose logs --tail 5` showed shutdown lines right after a start | The new container hadn't logged yet, so those were the old container's last lines | `docker compose logs --since 2m` |
| `ssh -T` said `Unable to access repository path` | The repositories folder doesn't exist until the first repo is created | Created the first repo and the error went away |
| `git push` rejected, "diverged 1 and 1" | I'd made a commit in the web UI while also committing locally | `git fetch`, `git log --oneline --graph --all`, `git pull --rebase`, `git push` |
| `git rebase --continue` said "no rebase in progress" | The rebase had no conflicts, so it had already finished | Nothing to fix |
| The backup script edit passed `bash -n` but would have deleted my repos | The new backup paths ended up on the `rm -rf` cleanup line, after a trailing `\` | Caught by reading the diff before installing. Moved the paths back onto the `restic backup` line. `bash -n` checks grammar, not meaning |

## What I'd harden next

- [x] Turn on 2FA (TOTP) for the admin account, now that the secret key is real (done 2026-12-06)
- [ ] Do a restore drill: restore the `gitea` snapshot into a scratch folder, start a throwaway Gitea on another port and check that the repos and the login work
- [ ] Add Gitea to [Backrest](../infrastructure/backrest.md) (a plan plus a hook in `shinas-hooks.sh`) before the old 03:30 script is retired, so it doesn't quietly drop out of the backups
- [ ] Use `ssh-agent` on Windows so I don't type my key passphrase on every push
- [ ] An Uptime Kuma monitor and a Homepage tile
- [x] Pull mirrors of my GitHub repos as an extra copy (done 2026-12-06, all repos)
- [ ] A reminder a week before the GitHub mirror token expires, so the mirrors don't quietly stop syncing
- [ ] Have the mirror script read my repo list from the GitHub API, so new repos get mirrored without editing the script
- [ ] If I ever want it reachable from outside: a Cloudflare Tunnel hostname plus Cloudflare Access for the web UI only, with git over SSH staying on Tailscale

## What I learned

- Rootless Gitea runs its own SSH server, separate from the host's. The `git` user in clone URLs is Gitea's, not a Linux account.
- Container port and host port are different things. Gitea listens on `3000` inside the container, the host maps `3030` to it, and the site URL has to use the host side.
- The install page isn't the whole config. `app.ini` is the real source of truth, and Gitea should be stopped before editing it.
- Secrets never go in a chat or a ticket. Redact them, or generate them straight into the file.
- SQLite can be backed up while the app is running, with its online-backup API plus `PRAGMA integrity_check` on the copy. It's the same method my Vaultwarden backup uses.
- `bash -n` only checks syntax. Reading the `diff` before installing is what caught a line that would have deleted my repos.
- "Diverged" means both sides have commits the other one lacks, and `git pull --rebase` replays mine on top.
- A **migration** copies a repo once, while a **mirror** keeps pulling changes on a schedule. A mirror is the right fit for a backup, because GitHub stays the one place I make changes.
- **Fine-grained tokens** let me give a tool exactly one permission (read my code) instead of my whole account. Least privilege applies to tokens too.
- Anything I can click in Gitea's web UI, I can also do with its **REST API**. One PowerShell loop did 17 migrations in a few seconds.
- `Read-Host -AsSecureString` keeps secrets out of the screen and the shell history. I also learned I didn't need an **Administrator** PowerShell for a script that only talks to a web API.
