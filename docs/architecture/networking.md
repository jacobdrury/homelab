# Networking

Homelab VLAN (UniFi), DNS/TLS (`lab.jacobdrury.com`), and Tailscale. Leans: [decisions](../decisions.md).

## UniFi (homelab VLAN)

Dedicated **homelab VLAN**, isolated from trusted LAN / IoT, with **selective** allow rules (e.g. admin → lab; deny lab → sensitive VLANs by default).

**Gate before Talos:** lab hosts (scarif, yavin, future CPs) move off flat `192.168.1.0/24` onto this VLAN first. Manage with **OpenTofu** (`infrastructure/unifi/`) — not UI-only.

### Addressing (VLAN 5 — homelab)

| Resource | IP | Notes |
|----------|-----|--------|
| Subnet | `192.168.5.0/24` | UniFi network **`Homelab`** (VLAN 5) |
| DHCP pool | `.50–.254` | Leaves `.10–.22` for static infra / VIPs |
| **scarif** | `.10` static | NFS/iSCSI — static on host + reservation |
| **yavin** | `.11` static | Talos CP #1 |
| **hoth** | `.12` static | Talos CP #2 (Phase 4) |
| **endor** | `.13` static | Talos CP #3 (Phase 4) |
| **naboo** | `.14` static | Talos worker (interim) |
| API / VIP | `.20` reserved | Optional future **API** VIP; DNS may point here at 3 CPs |
| Envoy VIP | `.21` | Ingress front door — real secondary IP on yavin today; HA in Phase 4 |
| Pi-hole DNS VIP | `.22` | Cilium L2 LoadBalancer (UDP/TCP 53) |
| `k8s.lab.jacobdrury.com` | → `.11` (now) | Kubernetes API endpoint — [decisions](../decisions.md) |

### Unraid IP

| Approach | Verdict |
|----------|---------|
| **Static on Unraid** outside DHCP pool (e.g. `.10`) | **Preferred** — stable for NFS if controller is down |
| UniFi fixed IP / reservation only | Weaker at Unraid boot |
| Both | Optional niceness |

Example scheme (pick numbers that fit your UniFi site): see table above. **scarif** retired `192.168.1.10` (Aug 2026); update [inventory](../inventory.md) when other hosts move.

### UniFi IaC

OpenTofu under `infrastructure/unifi/` (API key in 1Password). **Zone-Based Firewall** (UniFi OS 9+) via `unifi_firewall_zone` + `unifi_firewall_zone_policy` — not legacy LAN_IN.

- **Zones:** `Drury` · `Homelab` · **`IoT`** · `Isolated` (Guest + Camera)  
- **Drury → Homelab:** allow all (mgmt + NFS + Pi-hole DNS VIP); return traffic auto-allowed  
- **Drury → IoT:** allow all (printers, smart-home admin from trusted LAN); return traffic auto-allowed  
- **Homelab → Drury:** transitional Envoy → Proxmox only  
- **Homelab → IoT:** **allow all** (HA on k8s reaches devices; return traffic auto-allowed)  
- **IoT → Homelab:** Envoy VIP `.21` **:80/:443** + Pi-hole DNS VIP `.22` **:53**  
- **Homelab → Isolated (Guest/Camera):** deny  
- **Isolated → Homelab:** Pi-hole DNS VIP `.22` **:53** only  
- **Homelab → Internet:** External zone defaults (allow)  
- **mDNS (Multicast DNS):** **on** for Drury, Homelab, and IoT; **off** for Guest/Camera — UniFi reflects `_hap._tcp` / chromecast / similar between those VLANs so HA can discover HomeKit devices on IoT (`network.tf`)  

**LAN DNS path:** DHCP advertises each VLAN **gateway**; UniFi forwards to Pi-hole VIP **`192.168.5.22`** (WAN DNS on Internet 1). That keeps UniFi domain-based VPN traffic routes working while Pi-hole still filters. Talos patches prefer `.22` then Cloudflare — re-apply machine config when convenient. HA uses `dnsConfig.ndots: "2"`.

**IPv6:** WAN Internet 1 uses **DHCPv6 + PD** (AT&T). The ISP currently hands out a single **/64**, so only **Drury** runs PD + RA/SLAAC; other VLANs stay IPv4-only until a larger prefix is available. Domain-based VPN traffic routes remain IPv4-only — IPv6 to those destinations may still use the native WAN unless you add matching policy later.
- Codify static reservations for scarif, yavin, and `k8s.lab` target  
- Don’t IaC every Wi‑Fi tweak on day one  

**Prerequisite:** ~~enable ZBF on the UDM~~ **Done** (Sep 2026). Zones + policies in `infrastructure/unifi/firewall.tf`. After migration, disable leftover classic **Traffic Rules** / broken Internal-zone leftovers in the UI so only Git-owned policies apply.

## Domain & DNS

| | |
|--|--|
| Base zone | `lab.jacobdrury.com` (under `jacobdrury.com`) |
| Registrar today | Squarespace |
| DNS for automation | **Cloudflare** (Squarespace has no usable DNS API for LE) |
| Later | Transfer registration → Cloudflare Registrar |

The apex `jacobdrury.com` and `www` belong to the [jacob-drury](https://github.com/jacobdrury/jacob-drury) repo, which manages their DNS with its own OpenTofu project.

### IaC (Cloudflare)

**OpenTofu from day one** — not a later catch-up. Phase 1.5 exit requires DNS in Git.

| Layer | Tool | Owns |
|-------|------|------|
| Static records | OpenTofu → `infrastructure/cloudflare/` | Pages apex/`www`, `lab` zone, **`k8s.lab.jacobdrury.com`** |
| App hostnames (optional) | external-dns | From HTTPRoutes |
| ACME TXT | cert-manager | Ephemeral — not in Tofu |

### Infra DNS (`*.lab.jacobdrury.com`)

**Phase 1.5** — OpenTofu creates **DNS-only** (grey cloud) A records in Cloudflare. Use these instead of raw IPs on the homelab VLAN.

| FQDN | Points to | Role |
|------|-----------|------|
| `scarif.lab.jacobdrury.com` | `192.168.5.10` | NAS / NFS |
| `yavin.lab.jacobdrury.com` | `192.168.5.11` | Talos CP #1 |
| `k8s.lab.jacobdrury.com` | `192.168.5.11` | Kubernetes API (same node until VIP) |
| `hoth.lab.jacobdrury.com` | `192.168.5.12` | Talos CP #2 (Phase 4) |
| `endor.lab.jacobdrury.com` | `192.168.5.13` | Talos CP #3 (Phase 4) |
| `naboo.lab.jacobdrury.com` | `192.168.5.14` | Talos worker on scarif (**live**) |

**Apps:** `*.lab.jacobdrury.com` A records → **Envoy VIP `192.168.5.21`** (secondary IP on yavin; hostNetwork Envoy). Download stack (`sonarr` / `sonarr-tv` / `prowlarr` / `qbittorrent` / `cleanuparr` / `unmanic`), Uptime Kuma, and Shelf go Envoy → **Authentik Proxy** → in-cluster Services. Jellyfin and Home Assistant go Envoy → in-cluster Service (HA uses Authentik **OIDC** custom component). Pi-hole admin → Authentik Proxy → in-cluster Service. DNS via OpenTofu and/or external-dns from HTTPRoutes.

### Transitional reverse-proxy (strangler)

Final hostnames were published early; media + Home Assistant backends are now in-cluster:

```text
Client → https://jellyfin.lab.jacobdrury.com → Envoy → Jellyfin Service in prd
Client → https://sonarr.lab.jacobdrury.com → Envoy → Authentik → Sonarr Service
Client → https://homeassistant.lab.jacobdrury.com → Envoy → HA Service (+ Authentik OIDC in-app)
Client → https://pihole.lab.jacobdrury.com → Envoy → Authentik → Pi-hole Service
```

`arr.lab.jacobdrury.com` and `arr.homelab.com` are **retired** (no A records). Homepage links only to `*.lab` names. Remaining transitional proxies: scarif / proxmox UIs (not app cutovers).

**Resolving names on LAN**

Pi-hole forwards `lab.jacobdrury.com` to Cloudflare (`1.1.1.1` / `1.0.0.1`) via ConfigMap dnsmasq (`clusters/prd/apps/pihole/`). Infra and app records live in `infrastructure/cloudflare/` (+ external-dns later). Answers are **RFC1918** (grey cloud only — never proxied).

**Legacy `*.homelab.com`** — shrinking local host-records in `configmap-dnsmasq.yaml` (`arr.homelab.com` gone); not part of the long-term `*.lab` model.

LAN DHCP on all VLANs advertises the **VLAN gateway**; UniFi WAN DNS forwards to Pi-hole VIP **`192.168.5.22`** (OpenTofu). Required for UniFi domain-based VPN traffic routes. **`*.lab` stays in Cloudflare** — no Tailscale split DNS change.

### Same URLs at home and away

Cloudflare is the **single source of truth** for what IP a `*.lab` name resolves to. At home and away the **answer is the same** (e.g. `jellyfin.lab` → `192.168.5.11`). Away from home you also need **routing** to that private IP.

| Piece | Role |
|-------|------|
| **Cloudflare** | Authoritative `*.lab` records (OpenTofu + external-dns) |
| **UniFi gateway** | DHCP DNS on every VLAN; domain match for VPN traffic routes |
| **Pi-hole (LAN only)** | Upstream from gateway (WAN DNS); ad blocking; forwards `*.lab` → Cloudflare |
| **Tailscale split DNS** | Off-LAN: send `lab.jacobdrury.com` → **Cloudflare** (`1.1.1.1` / `1.0.0.1`) — not via Pi-hole |
| **Subnet router** | Advertise `192.168.5.0/24` so tailnet clients can reach Homelab RFC1918 addresses |

**Why not Pi-hole on Tailscale?** Same Cloudflare answers either way; direct split DNS drops a tailnet hop. Pi-hole is for **LAN ad blocking**, not required on the tailnet path. Legacy `*.homelab.com` names retire with the k8s migration — not a reason to route tailnet DNS through Pi-hole.

```mermaid
flowchart TB
  subgraph home [At home]
    B1[Browser] --> GW[UniFi gateway DNS]
    GW --> PH1[Pi-hole]
    PH1 --> CF[Cloudflare]
    CF --> IP[192.168.5.11]
    B1 --> IP
  end

  subgraph away [Away + Tailscale]
    B2[Browser] --> SD[Split DNS]
    SD --> CF2[Cloudflare 1.1.1.1]
    CF2 --> IP2[192.168.5.11]
    B2 --> SR[Subnet router]
    SR --> IP2
  end
```

**Do not** use Cloudflare orange cloud or public A records for lab apps — private IPs stay DNS-only.

### Kubernetes API

| Record | Purpose |
|--------|---------|
| **`k8s.lab.jacobdrury.com`** | Talos / kubeconfig API endpoint — stable name from first bootstrap |

Single-node: Tofu A record → **yavin** on homelab VLAN. At 3 CPs: same name → VIP or updated target (no kubeconfig hostname change).

### Environments → hostnames

| Env | When | Hostnames |
|-----|------|-----------|
| **prd** | Now | `*.lab.jacobdrury.com` (no `prd` in name) |
| **stg** | Later | `*.stg.lab.jacobdrury.com` |

## HTTPS

**Envoy Gateway** terminates TLS on Homelab VLAN ingress VIP **`192.168.5.21`**. Today that address is a **real secondary IP on yavin** with Envoy on **hostNetwork** `:80`/`:443` (not Cilium L2 LB — same-node Tailscale FORWARD to an L2-announced VIP hairpins and fails). **cert-manager + Let’s Encrypt DNS-01** via Cloudflare — wildcard **`*.lab.jacobdrury.com`** Secret `lab-wildcard-tls` on `Gateway/lab`.

### Phase 4 — keep `.21`, make it HA

Do **not** change Cloudflare `app_hosts` when **hoth** / **endor** join. Only change what answers ARP for `.21`:

1. Prefer **kube-vip** (or VRRP) owning `192.168.5.21` on control-plane nodes, with Envoy as a DaemonSet / `hostNetwork` (or anti-affinity Deployment) on CPs so the VIP holder always has a local Envoy.
2. Alternative: restore Cilium L2 for `.21` only if the Tailscale Connector and L2 lease / Envoy backends are not forced onto the same-node FORWARD path that broke remote `*.lab` access.
3. API VIP stays separate (**`.20`**) — do not conflate Envoy `.21` with `k8s.lab`.

### Certificates

| Scope | How |
|-------|-----|
| **k8s apps** (`argocd.lab`, apex `lab.jacobdrury.com` Homepage, …) | Wildcard Certificate → Envoy HTTPS listener |
| **Legacy UIs** (`scarif.lab`, `proxmox.lab`, …) | Same wildcard; HTTPRoute → host IP |
| **ACME** | DNS-01 TXT in Cloudflare (ephemeral; not in OpenTofu) |
| **scarif** (Unraid) | **Envoy reverse-proxy** → `http://192.168.5.10:80` — LE on Envoy; Unraid stays HTTP internally. **Today:** `http://scarif.lab` still works; **next:** HTTPRoute → `https://scarif.lab` |
| **Not used** | Cloudflare proxy (orange cloud), Cloudflare Tunnel, Tailscale certs for `*.lab` names |

### Access (LAN and Tailscale)

Same hostname and certificate — e.g. **`https://argocd.lab.jacobdrury.com`** (verified Sep 2026):

1. DNS → gateway → Pi-hole (LAN) or Cloudflare (Tailscale split DNS) → **`192.168.5.21`**
2. **LAN:** route to Envoy VIP `:443`
3. **Away:** split DNS → Cloudflare + subnet router → Envoy `:443` (real host IP — works through Tailscale Connector)
4. Envoy → HTTPRoute → pod **or** legacy VM/Unraid HTTP (transitional)

```mermaid
flowchart LR
  Client[Browser]
  DNS[Pi-hole / split DNS]
  CF[Cloudflare records]
  Envoy[Envoy :443]
  CM[cert-manager LE]
  App[Pod or legacy VM / scarif]

  Client --> DNS --> CF
  CF -->|A record| Envoy
  CM --> Envoy
  Envoy --> App
```

- **LAN:** DHCP → VLAN gateway → Pi-hole VIP **`192.168.5.22`** (OpenTofu; supports UniFi VPN domain routes)
- **Remote:** Tailscale split DNS → **Cloudflare** + subnet router — **same URLs**, not `*.ts.net`
- **Not** public by default; add Cloudflare Tunnel / Funnel only if needed later

## Tailscale

Remote access to **`*.lab.jacobdrury.com`** uses **split DNS + subnet router** (standard homelab pattern for RFC1918 names in public DNS). MagicDNS `*.ts.net` names are optional; they are **not** the primary app URLs.

### Components

| Piece | Role | When |
|-------|------|------|
| **Agent Mac** | Tailscale client; split DNS + accept routes | **Now** |
| **homelab02** | Drury route only (Homelab advertise **off**) | Until pc (black) leaves |
| **K8s operator** | **Steady** Homelab subnet router — advertise **`192.168.5.0/24`**; L7 Ingress / L3 expose for per-service `.ts.net` | **Live** |
| **CI (`tag:ci`)** | Ephemeral GHA nodes — UniFi via subnet; Kuma API via L7 Ingress | **Live** — [opentofu-ci](../setup/opentofu-ci.md) |
| **scarif** | Optional Tailscale client (Unraid plugin) — not required if Envoy + subnet router cover admin | Optional |
| **Exit node** | **Not** on lab hosts — homelab02 exit node **disabled** (Aug 2026) | |

### Split DNS (Tailscale admin)

Configure in Git — `infrastructure/tailscale/` (`moon run tailscale:apply`). Or once in [login.tailscale.com/admin/dns](https://login.tailscale.com/admin/dns) if importing:

| Setting | Value |
|---------|--------|
| **Split DNS domain** | `lab.jacobdrury.com` |
| **Nameserver** | **Cloudflare** — `1.1.1.1` or `1.0.0.1` (resolves authoritative zone; same RFC1918 answers as LAN) |

Optional: route all tailnet DNS through Pi-hole only if you want **ad blocking away from home** — not required for `*.lab`.

Clients must **accept subnet routes** (Tailscale app → use subnets / `tailscale set --accept-routes=true`).

### Subnet router timeline

| Phase | Subnet router | Routes |
|-------|---------------|--------|
| **Interim** | **homelab02** (pc black) | `192.168.1.0/24`, `192.168.5.0/24` — approve in admin; disable before gaming PC retires |
| **Steady (Phase 2+)** | **Tailscale operator** on `prd` | **`192.168.5.0/24`** — Homelab only; drop `.1/24` after Pi-hole and apps leave Drury VLAN |
| **Retired** | homelab02 | No lab routes — personal Tailscale optional |

```bash
# Interim only (homelab02) — remove after cluster operator is live
tailscale set --advertise-routes=192.168.1.0/24,192.168.5.0/24
```

Operator Connector is live (`prd-homelab-router`). Tailnet DNS + ACL + **HTTPS** live in `infrastructure/tailscale/`.

### OpenTofu CI reachability

| Target | Path |
|--------|------|
| UniFi gateway | `--accept-routes` → `192.168.5.1:443` |
| Uptime Kuma API | L7 Ingress `https://uptime-kuma.<tailnet>.ts.net` (Serve; bypasses Authentik) — **not** Homelab subnet |

**L7 vs L3:** HTTP apps use Tailscale **Ingress** (Serve + LE). Raw TCP (Minecraft) uses Service **`tailscale.com/expose`**. Cilium must set `socketLB.hostNamespaceOnly` for L3 DNAT — [games](games.md#https-on-tsnet) · [opentofu-ci](../setup/opentofu-ci.md).

Free Personal plan is enough until limits hit. Agents: [agents](agents.md).

### Friend access (Jellyfin + Minecraft)

**You:** subnet router + `*.lab` (above).

**Friends:** Tailscale k8s operator — **L7 Ingress** for Jellyfin (`https://jellyfin.<tailnet>.ts.net`, LE cert), **L3 Service expose** for Minecraft (`minecraft.<tailnet>.ts.net:25565`, TCP). ACL `group:friends` → `tag:shared` only; friends **do not** use subnet routes or `--accept-routes`.

**MagicDNS naming:** hostname prefix (`jellyfin`, `minecraft`) in k8s GitOps; tailnet suffix (`*.ts.net`) renamed once in admin console (word list only — not arbitrary, not OpenTofu). Phase 6 — [games](games.md#friend-access--tailscale).
