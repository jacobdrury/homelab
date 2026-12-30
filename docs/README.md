# Homelab docs

Planning and architecture docs for the GitOps homelab. **OpenTofu** modules live under `infrastructure/` (DNS, UniFi, Tailscale); **Helm/Argo** under `apps/` and `clusters/`.

| Doc | What it is |
|-----|------------|
| [Inventory](inventory.md) | What exists **today** |
| [Architecture overview](architecture/overview.md) | Goals, topology, hardware end state, non-goals |
| [Naming (Star Wars planets)](architecture/naming.md) | Host codenames (`scarif`, `yavin`, …) for agents and operators |
| [Kubernetes platform](architecture/platform.md) | Talos stack, apps, repo layout |
| [Storage (Unraid)](architecture/storage.md) | Disks, NFS + iSCSI, shares |
| [Networking](architecture/networking.md) | UniFi VLAN, DNS/TLS, Tailscale, domains |
| [IaC](architecture/iac.md) | OpenTofu vs Helm/Argo; what lives in Git; manual exceptions |
| [GPU](architecture/gpu.md) | Jellyfin encode (optional; direct play OK) |
| [Media / VPN](architecture/media.md) | *arr + qBit + Jellyfin on k8s; Mullvad for peers, UI off-VPN |
| [Home Assistant](architecture/home-assistant.md) | Container 2026.12.4 + CNPG + Authentik OIDC (groups → owner) |
| [Pi-hole](architecture/pihole.md) | Stateless Deployment ×3; ConfigMaps; LB VIP `.22`; Authentik UI |
| [Games (ATM10)](architecture/games.md) | Minecraft server + friend access via Tailscale `.ts.net` |
| [Secrets](architecture/secrets.md) | 1Password → cluster |
| [Agent access](architecture/agents.md) | Cursor / AI operators on the tailnet |
| [Roadmap](roadmap.md) | Phased migration checklists |
| [Decisions](decisions.md) | Locked leans (single source of truth) |

| Start with [overview](architecture/overview.md) + [decisions](decisions.md), then use [roadmap](roadmap.md) as the working checklist.

## Setup

| Doc | What it is |
|-----|------------|
| [Infrastructure README](../infrastructure/README.md) | OpenTofu apply order (`cloudflare/`, `unifi/`, `tailscale/`) |
| [Local tools](setup/local-tools.md) | Homebrew, 1Password CLI, proto/moon, OpenTofu env, **`connect/`** |
| [OpenTofu CI](setup/opentofu-ci.md) | GitHub Actions + `moon ci` + R2 + Tailscale `tag:ci` |
| [Cluster connect](../connect/README.md) | kubectl / talosctl / k9s via direnv + moon |
| [Phase 1.5 preflight](setup/phase-1.5-preflight.md) | Locked VLAN + DNS answers (**complete** · Aug 2026) |
