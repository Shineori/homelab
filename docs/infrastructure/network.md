# Network

```mermaid
flowchart TB
    internet((Internet))
    cf[Cloudflare Tunnel]
    playit[playit.gg]
    subgraph LAN[Home LAN]
        nas[ShiNAS]
        srv[ShineoriServer]
        pc[Windows PC]
    end
    internet --> cf --> nas
    nas -. tunnel routes over LAN .-> srv
    internet --> playit --> srv
```

## Remote access strategy

| Method | Used for | Why |
|---|---|---|
| Cloudflare Tunnels (two) | One tunnel per domain: the main domain's tunnel runs on ShiNAS and also reaches ShineoriServer's apps over the LAN; a second domain has its own tunnel on ShineoriServer (see [Cloudflare Tunnel](../services/cloudflared.md)). The Dawarich website, Vaultwarden's `/admin`, the addy.io web UI and Dozzle are gated by Cloudflare Access + Authentik. | No open ports, home IP hidden, HTTPS for free |
| playit.gg | Minecraft (Terraria used it too, now retired) | Raw TCP/UDP game traffic |
| Router port forwards | [addy.io](../services/addy.md) inbound mail and [RustDesk](../services/rustdesk.md) | Neither one speaks HTTP, and both have to be reachable by people outside my network. Only the exact ports are forwarded, and the server's firewall allows only those |
| Tailscale | NAS admin panel, SearXNG, Uptime Kuma, Karakeep, Jellyfin, Omada Controller ([details](../services/tailscale.md)) | Only my own devices use them |
| LAN only | Flowcase, Ghiro, Paperless, the *arr stack | Don't need to be on the internet |
| Backups | ShineoriServer → append-only restic server on ShiNAS (port 8500); Windows PC ← append-only `rest-reader` on ShiNAS (port 8501), both LAN-only | See [Backups](backups.md) |

## Conventions
- Containers run as PUID 1000 / PGID 100
- All stacks consolidated under `~/docker/<service>`
- Servers use fixed addresses that the tunnel routes and monitors depend on (real IPs are kept out of this public repo)
- The home network is split into VLANs for servers, family devices, IoT and guests ([full write-up](vlan-segmentation.md)). I practiced first in the [OPNsense lab](../services/opnsense-lab.md).
