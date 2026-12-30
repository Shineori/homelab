# RustDesk

> My own remote desktop server, so I can help friends and reach my PC without depending on TeamViewer

| | |
|---|---|
| **Host** | ShineoriServer |
| **Category** | Networking |
| **Status** | 🟡 in progress: the server is live and reachable from outside, client testing is next |
| **Exposed?** | Yes, on purpose: TCP `21115` to `21117` and UDP `21116`, forwarded by my router. The web client ports (`21118`, `21119`) are not forwarded |
| **Version** | RustDesk Server OSS `1.1.16`, pinned by tag |

Compose file: [`stacks/rustdesk/`](https://github.com/shineori/homelab/tree/main/stacks/rustdesk)
Upstream: [rustdesk/rustdesk-server](https://github.com/rustdesk/rustdesk-server)

## Why I run it

I used TeamViewer for remote access, and I didn't want to rely on a company's servers for something that can control my PC. RustDesk works the same way (an ID and a password), but I can run the server part myself.

The app everyone installs is still the official RustDesk client. What I host is the piece in the middle that TeamViewer normally owns: the server that finds devices and connects them.

## Architecture

```mermaid
flowchart LR
    me([My device]) -- "ID lookup, port 21116" --> s
    friend([Friend's PC]) -- "registers its ID, port 21116" --> s
    subgraph s [ShineoriServer]
        hbbs[hbbs<br/>ID server]
        hbbr[hbbr<br/>relay]
    end
    me <-. "direct connection when possible" .-> friend
    me -- "relay fallback, port 21117" --> hbbr
    hbbr --> friend
```

| Piece | Job |
|---|---|
| `hbbs` | The phone book: devices register their ID here, and it introduces two devices to each other |
| `hbbr` | The backup line: passes the session through when the devices can't connect directly |
| `data/` | The server's key pair and its device database. Clients need the public key, and the private key never leaves the server |

| Port | Protocol | Used for |
|---|---|---|
| `21115` | TCP | NAT type test |
| `21116` | TCP and UDP | ID registration and connecting devices |
| `21117` | TCP | Relay |
| `21118`, `21119` | TCP | Web client only, not forwarded |

## Security decisions

| Decision | Why |
|---|---|
| Key required on both services (`-k _`) | Without it, the relay accepts anyone who finds it. With it, a client needs my server's public key |
| Port forwards instead of Tailscale | Friends need to reach it without joining my private network, and my phone can stay on its normal VPN |
| Not behind the Cloudflare Tunnel | RustDesk uses its own protocols instead of HTTP, so my usual tunnel setup doesn't fit. The DNS record is DNS only |
| Only the needed ports are open | The web client ports stay closed because I don't use the web client |
| Allowed port by port in the server's firewall | The server has an allow-list firewall that refuses everything else from outside |
| Image pinned to an exact version | Same as my other services: I update on purpose, after reading the release notes |
| One-time passwords for friends | The password changes, so an old one can't be used to get back in. A permanent password is only for my own devices |

**The trade-off:** this is one of the few services with ports open on my router, and its DNS record shows my home IP. That's the cost of letting friends connect without a VPN.

## Setup notes

1. **Server**, in `~/docker/rustdesk`: set the relay address in `docker-compose.yml` to the public hostname, then run `docker compose up -d`.
2. **Public key:** `cat data/id_ed25519.pub`. Clients need this value. Never share `data/id_ed25519`, which is the private key.
3. **DNS:** an `A` record for the hostname pointing to the home IP, set to **DNS only**.
4. **Router:** forward TCP `21115`, TCP and UDP `21116`, and TCP `21117` to the server.
5. **Server firewall:** allow the same ports. My firewall script has a trial mode that removes the rules after 5 minutes unless I confirm, so a mistake can't lock me out.
6. **Restart** after the DNS record exists (`docker compose restart`), then check that the `hbbs` log lists the hostname under `relay-servers`.
7. **Test from outside** with an online port checker that connects from other networks, not from inside the house.
8. **Clients:** in **Settings > Network > ID/Relay server**, enter the hostname as the ID server and paste the public key. The bottom of the window should say **Ready**.

To help a friend, they set up the same two values once, then send me their ID and one-time password.

## Troubleshooting log

| Date | Symptom | Cause | Fix |
|---|---|---|---|
| 2026-12-29 | `relay-servers=[]` in the `hbbs` log | The container started before the DNS record existed, so the hostname was dropped | Added the record and restarted the containers |
| 2026-12-29 | The router refused a second rule for port `21116` | My router doesn't allow two rules on the same outside port, even with different protocols | Split the forwards by port, with one rule for `21116` covering TCP and UDP |
| 2026-12-29 | Every port looked open in the first outside test | The test went out through my VPN, which reported every port as open, even unused ones | Tested an unused port as a control, then switched to a checker on other networks |
| 2026-12-29 | "Connection refused" from outside, while the LAN worked | The server's own allow-list firewall was rejecting the new ports. The router got blamed first | Counted packets arriving at the server to prove the forward worked, then added the ports to the allow-list |
| 2026-12-29 | The hostname stopped pointing at my house | Rebooting the router during troubleshooting gave me a new public IP | Updated the DNS record |

## What I'd harden next

- [ ] Finish client testing: one session over cellular, then uninstall TeamViewer
- [ ] Automatic DNS updates for this hostname, so a new home IP doesn't break it
- [ ] Add `data/` to the nightly backup. Losing it means a new key on every client
- [ ] Two-factor authentication and a strong permanent password on my own PC
- [ ] An Uptime Kuma monitor for the ID server and relay ports

## What I learned

- Self-hosting a tool can mean hosting only the server. The official client is just the phone, and the server is the phone company.
- "Connection refused" and "timed out" mean different things. Refused means something answered and said no, which is a clue about where to look.
- Follow the traffic one hop at a time: DNS, router, server firewall, then the app. Guessing cost me a router reboot I didn't need.
- Always test a port that should be closed. If it looks open too, the test is wrong.
- A home IP can change at any reboot, so anything that points at it needs automatic updates.
