# Ingress & TLS

This document covers how services are exposed, the two supported exposure setups, and TLS configuration. For the principles behind these choices, see [SOLUTION.md](./SOLUTION.md).

There are two supported setups. They are mutually exclusive per environment and controlled entirely by `global.certs` in the environment values file.

| Setup | Use when | TLS |
|---|---|---|
| **Localhost-only** | No public domain; access via node or Telepresence | None |
| **ACME + split-horizon DNS** | Public domain with DNS challenge support (e.g. Cloudflare) | Automatic via ACME |

---

## The `charts/ingressroute` Local Chart

`charts/ingressroute` is a generic Traefik IngressRoute renderer. It accepts a `routes:` list and renders one `IngressRoute` resource per entry. It is intentionally minimal — a rendering utility with no opinions about TLS or entrypoints. Those come from environment values.

Multiple releases use it to batch-render routes for a namespace. See `releases/` for current consumers.

---

## Setup 1: Localhost-only

Services are bound to `*.localhost` hostnames and served on Traefik's `web` entrypoint (HTTP, no TLS). They are reachable from:
- **The K3s node itself** — `*.localhost` resolves to `127.0.0.1` via systemd-resolved.
- **A developer machine** — via Telepresence (see below).

Nothing is reachable from the broader network. This is the default when `global.certs` is not set.

### How in-cluster DNS works

K3s ships CoreDNS as the cluster DNS resolver. Services are reachable at `<service>.<namespace>.svc.cluster.local`. CoreDNS does not do anything special for `*.localhost` — those hostnames are used only as Traefik `Host()` match rules. When a request arrives at Traefik with a matching `Host` header, Traefik proxies it to the backend service via its ClusterIP.

### Accessing localhost-only services from a dev machine (Telepresence)

[Telepresence](https://www.telepresence.io/) creates a bidirectional network bridge between your local machine and the cluster. Once connected:

- Cluster services are reachable by their full DNS names (`prometheus-server.observability.svc.cluster.local`).
- Cluster DNS is forwarded to your machine's resolver, so names resolve correctly.
- You can reach localhost-only IngressRoutes by sending requests directly to the backend service DNS name, bypassing Traefik entirely.

**Connect:**

```sh
telepresence connect
```

**Access a backend service directly:**

```sh
# Prometheus
curl http://prometheus-server.observability.svc.cluster.local:80

# Loki
curl http://loki.observability.svc.cluster.local:3100/ready

# Tempo
curl http://tempo.observability.svc.cluster.local:3100/ready
```

**Disconnect:**

```sh
telepresence quit
```

The `traffic-manager` is managed separately from Helmfile — install it once with:

```sh
helm install --create-namespace --namespace ambassador traffic-manager \
  oci://ghcr.io/telepresenceio/telepresence-oss
```

### Environment config

No `global.certs` key is needed. Omitting it enables localhost-only mode:

```yaml
global:
  domain:
    base: ""          # unused in localhost mode
    sitemap:
      grafana: grafana
      prometheus: prom
      # ...
  # certs: not set
```

Per-release files default to the `web` entrypoint and no TLS stanza when `global.certs` is absent.

---

## Setup 2: ACME domain with split-horizon DNS

Services are bound to fully qualified hostnames under `global.domain.base` (e.g. `homelab.example.com`) and served on Traefik's `websecure` entrypoint with TLS certificates issued automatically via the ACME DNS challenge. No HTTP challenge or public port 80 exposure is required.

### Split-horizon DNS

Split-horizon DNS means the same hostname resolves to different IPs depending on where the request originates:

- **External resolvers** (public internet): `*.homelab.example.com` → your WAN IP (managed at your DNS provider, e.g. Cloudflare).
- **Internal resolver** (your home network): `*.homelab.example.com` → the LAN IP of the K3s node (e.g. `192.168.1.100`).

This gives internal clients a direct path to the node without hairpinning through your router, while external clients still reach the stack via your WAN IP.

Configure split-horizon at your **local DNS resolver** — typically a router, Pi-hole, or AdGuard Home:

```
# Example: AdGuard Home → Filters → Custom filtering rules
*.homelab.example.com → 192.168.1.100
```

Or as a Pi-hole custom DNS entry:

```
# /etc/pihole/custom.list
192.168.1.100  grafana.homelab.example.com
192.168.1.100  git.homelab.example.com
192.168.1.100  home.homelab.example.com
```

### TLS via ACME DNS challenge

Traefik issues and renews certificates using the ACME DNS challenge. This requires:

1. A publicly routable domain managed by a DNS provider that has a Traefik-supported ACME DNS plugin (Cloudflare, Route53, etc.).
2. API credentials for that DNS provider, stored as a Kubernetes secret and referenced in the Traefik release values.
3. A `certResolver` configured in Traefik pointing to that provider.

The domain does **not** need to be publicly accessible via HTTP. The DNS challenge only requires that Traefik can write a DNS TXT record via the provider API. Internal-only setups work fine as long as the domain exists in a supported public DNS provider.

### Environment config

```yaml
global:
  domain:
    base: homelab.example.com
    sitemap:
      grafana: grafana       # → grafana.homelab.example.com
      prometheus: prom       # → prom.homelab.example.com
      gitea: git             # → git.homelab.example.com
      homarr: home           # → home.homelab.example.com
  certs:
    acme:
      resolver: cloudflare   # name of the Traefik certResolver
```

---

## TLS Reference

Per-release IngressRoute files render entrypoint and TLS stanza based on the state of `global.certs`:

| `global.certs` state | entryPoint | TLS stanza |
|---|---|---|
| Neither set | `web` | none |
| `acme` set | `websecure` | `certResolver: <resolver>` |
| `manager` set | `websecure` | `secretName: <release>-tls` |

> `manager` (cert-manager with an internal CA) is a third option for non-publicly-routable domains that need TLS without an internet-accessible DNS provider. It is not currently in use but is supported by the template logic in per-release files.

---

## Authentication

No authentication middleware is applied to any IngressRoute currently. All exposed services are assumed to be homelab-internal.

Prometheus and Alertmanager are worth noting: their routes grant full read/write access to metrics and alert silences to any request reaching Traefik. In localhost-only mode this is constrained to Telepresence sessions; in ACME mode, ensure the domain does not resolve externally until auth is in place.

Authentication will be added via OIDC. See [OIDC & Identity](./61_oidc.md) for the planned architecture.

---

## Hostname Rendering in Per-Release Files

Hostnames are never hardcoded. They are derived at render time from the environment sitemap:

```yaml
{{- $host := printf "%s.%s" (index .Values.global.domain.sitemap "grafana") .Values.global.domain.base }}
```

If a key is absent from `sitemap`, the hostname cannot be rendered — the convention is to omit the IngressRoute entirely for that service in that environment.
