# Environment Configuration & GitOps Structure

This document covers how cluster-wide configuration is declared, how per-release values files consume it, and how the repository is structured. For the principles behind these choices, see [SOLUTION.md](./SOLUTION.md).

---

## Overview

Since every release uses an upstream community chart, there is no single shared `values.yaml` schema. Each chart has its own native values structure maintained by upstream. Wrapping those charts in a custom schema would require forking them — defeating the purpose of using community charts.

Instead, all cross-cutting concerns are declared once in a **single environment values file** (`environments/<env>/values.yaml`). Per-release values files are `.gotmpl` files that read from this environment declaration and translate its semantics into whatever the upstream chart natively expects.

**The environment file is the single source of truth. Per-release `.gotmpl` files are pure translation — no policy lives in them.**

This means:
- Adding a new service endpoint is a one-line change in `sitemap` — no per-release file needs updating.
- Switching TLS mode is a one-key change in `global.certs` — all IngressRoute manifests re-render correctly.

---

## Repository Structure

```text
k3s-home/
├── helmfile.yaml.gotmpl          # Root entrypoint; defines environments and release ordering
├── environments/
│   └── <env>/
│       ├── values.yaml           # Active environment values (gitignored — contains real domains)
│       └── values.example.yaml   # Checked-in template for new operators
├── releases/
│   ├── baseline.yaml             # Phase 1: cluster-wide infrastructure (TLS options, DNS)
│   └── *.yaml                    # Phase 2+: application releases, grouped by concern
├── values/
│   └── <release-name>/
│       └── values.<env>.yaml.gotmpl   # Per-release translation of environment values
└── charts/                       # Local single-purpose stack utilities
    ├── ingressroute/             # Generic Traefik IngressRoute renderer
    ├── homepage/                 # Homepage dashboard chart
    └── technitium/               # Technitium DNS server chart
```

Releases are split across helmfiles executed in order by the root `helmfile.yaml.gotmpl`. Phase 1 establishes cluster-wide infrastructure that later phases depend on (TLS, DNS). Phase 2+ deploys application releases grouped by concern.

Environment-level globals are passed into every helmfile via `{{ toYaml .Values | nindent 8 }}`, making them available as `.Values.global.*` within any values file.

---

## Environment Values Schema

```yaml
# environments/homelab/values.yaml  (gitignored — real values)
# environments/homelab/values.example.yaml  (checked-in template)

global:
  cluster: homelab                  # Cluster name used by k8s-monitoring and labeling

  domain:
    base: homelab.example.com
    sitemap:
      grafana: grafana      # → grafana.homelab.example.com
      prometheus: prom      # → prom.homelab.example.com
      loki: logs            # → logs.homelab.example.com
      tempo: traces         # → traces.homelab.example.com
      gitea: git            # → git.homelab.example.com

  certs:
    acme:
      resolver: cloudflare          # Traefik certResolver name (DNS challenge)
    # manager:
    #   issuer: homelab-internal-ca # cert-manager ClusterIssuer name (internal CA)

  # ── User registry — one named identity per service ────────────────────────
  # Each entry defines the uid/gid that the service process runs as.
  # Per-release .gotmpl files reference these instead of hardcoding UIDs.
  users:
    grafana:
      uid: ...
      gid: ...
    # one entry per persistent service
```

The `sitemap` drives all IngressRoute hostname rendering. If a key is absent from `sitemap`, no external IngressRoute is rendered for that service. The `users` registry is the single source of truth for process identity — see [Security Contexts](./60_security.md) for how per-release files consume it.

---

## How Per-Release Files Consume the Environment

Per-release values files are named `values.<env>.yaml.gotmpl`. Helmfile renders them with the full environment values available as `.Values`. Each file's job is narrow: translate relevant globals into the keys the upstream chart expects, then set any release-specific tuning (resource limits, replica count, retention period) that has no global analogue.

Example for a backend service with a localhost-only IngressRoute:

```yaml
# values/prometheus/values.homelab.yaml.gotmpl

{{- $host := printf "%s.%s" (index .Values.global.domain.sitemap "prometheus") .Values.global.domain.base }}

server:
  extraArgs:
    web.enable-remote-write-receiver: ""
  retention: 14d
  resources:
    requests:
      memory: 256Mi
    limits:
      memory: 512Mi

extraObjects:
  - apiVersion: traefik.io/v1alpha1
    kind: IngressRoute
    metadata:
      name: prometheus
    spec:
      entryPoints:
        {{- if .Values.global.certs }}
        - websecure
        {{- else }}
        - web
        {{- end }}
      routes:
        - match: Host(`{{ $host }}`)
          kind: Rule
          services:
            - name: prometheus-server
              port: 80
      {{- if .Values.global.certs.acme }}
      tls:
        certResolver: {{ .Values.global.certs.acme.resolver }}
      {{- else if .Values.global.certs.manager }}
      tls:
        secretName: prometheus-tls
      {{- end }}
```

Key conventions:
- **Hostname is never hardcoded.** Always derived from `global.domain.sitemap` + `global.domain.base`.
- **TLS policy is never set in per-release files.** The `global.certs` block drives entrypoint and TLS stanza for every IngressRoute.
- **Release-specific tuning stays local.** Resource limits, retention periods, replica counts — anything with no global equivalent — are set directly in the per-release file using the upstream chart's native keys.

---

## Adding a Second Environment

Adding a staging cluster or alternate domain requires two steps:

1. Create `environments/<env>/values.yaml` with the overriding values.
2. Add a corresponding entry under `environments:` in `helmfile.yaml.gotmpl`.

```yaml
environments:
  homelab:
    values:
      - environments/homelab/values.yaml
  staging:
    values:
      - environments/staging/values.yaml
```

Release definitions in `releases/` are shared and need no duplication. Deploy with:

```sh
helmfile --environment staging apply
```
