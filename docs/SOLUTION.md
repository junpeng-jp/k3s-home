# K3s Homelab — Vision & Design Principles

This document is the governing manifest for this repository. It articulates what this project is trying to be, why it exists, and the principles that should guide every addition, change, or removal. Specific resource configurations, values schema references, and per-namespace setup instructions live in separate documents linked below.

**Implementation references:**
- [Environment Configuration & GitOps Structure](./10_environments.md)
- [Secrets Setup](./11_secrets.md)
- [Ingress & TLS Strategy](./12_ingress.md)
- [Observability Namespace](./40_observability.md)
- [Storage & Resource Sizing](./50_storage.md)
- [Security Contexts](./60_security.md)
- [OIDC & Identity](./61_oidc.md)

---

## Vision

**A production-grade, single-node homelab platform that runs quietly, recovers quickly, and stays comprehensible to one person.**

The goal is not to replicate enterprise infrastructure at home. It is to run real services, learn real operational patterns, and own a computing environment that can be rebuilt from source in a single session. Every architectural decision should be evaluated against that goal.

---

## Unique Value Propositions

### 1. Out-of-the-box observability

Metrics, logs, and traces are collected from any workload automatically. A new service needs only a pod annotation to get scraped and an OTLP endpoint to send traces; Grafana dashboards are provisioned without UI interaction. No pipeline editing, no scrape config changes, no manual datasource wiring.

### 2. Well-defined Bring Your Own Secrets (BYOS) contract

The stack declares exactly what credentials it needs in [`11_secrets.md`](./11_secrets.md). Pre-provision those secrets once, then `helmfile apply` handles the rest. No credential values ever touch git. The mechanism used to provision secrets (1Password Operator, External Secrets + SOPS, `kubectl create secret`) is the operator's choice.

### 3. Helmfile GitOps-ready

The full desired cluster state is expressed as committed files. A fresh node + pre-provisioned secrets + `helmfile apply` reproduces the entire stack with no manual steps. Running it twice on an already-converged cluster produces no changes.

### 4. Declarative ingress

Every externally-reachable service has an explicit Traefik `IngressRoute` defined in this repo. Subdomains, TLS policy, and internal-vs-external exposure are all version-controlled. No ad-hoc port-forwards, no hardcoded hostnames in release files.

---

## Design Principles

These principles are in priority order. When they conflict, the higher principle wins.

### 1. Use well-maintained official charts

All workloads use unmodified upstream Helm charts, configured via values files only. Configuration lives in `values` files — not in chart patches, wrappers, or forked sources.

- Chart versions are pinned. Upgrades are deliberate, not automatic.
- Local charts in `charts/` are single-purpose stack utilities (IngressRoute rendering, CRD application) — not forks or wrappers of upstream application charts.
- If an upstream chart cannot be configured to satisfy a requirement via values, question the requirement before patching the chart.

### 2. Environment templatization for consistency

`environments/homelab/values.yaml` is the single source of truth for cluster-wide policy: domain, TLS mode, security presets, resource sizing. Per-release `.gotmpl` files are pure translators — they consume environment values and emit upstream chart keys. They invent no policy of their own.

- No hostname, TLS configuration, or replica count is hardcoded in a per-release file.
- No ad-hoc `kubectl apply` of manifests that are not tracked in this repository.
- An in-cluster operator that stores authoritative state only in CRDs, with no GitOps sync loop, should be evaluated carefully before adoption.

### 3. Secrets are never in git — use a secrets manager

All releases reference credentials exclusively via `existingSecret`. No chart value in this repository contains a plaintext credential.

- `environments/homelab/values.yaml` is gitignored. `values.example.yaml` is the checked-in template.
- The provisioning mechanism (1Password Operator, External Secrets + SOPS, `kubectl create secret`) is orthogonal to this repository and need not be standardized here.
- The expected secret shape for every release is documented in [`11_secrets.md`](./11_secrets.md) before implementation.

### 4. Rootless containers by default, privileged by exception

Every workload runs with a non-root UID, read-only root filesystem, and all Linux capabilities dropped, unless an explicit host-access requirement makes this impossible.

- Privileged exceptions require a documented justification in the relevant values file or in [Security Contexts](./60_security.md).
- When an upstream chart defaults to a privileged security context without a technical reason, override it.
- The exception list is not expected to grow. Adding a new privileged workload requires justifying why the exception cannot be avoided.

### 5. Prefer monolith; keep a clear path to HA

This is a single-node environment. HA configurations provide no availability benefit and waste resources. The stack is designed for single-node operation, but storage tiers and component counts can be scaled up without structural rearchitecture.

- Replica counts are explicitly set to `1` for every release. PodAntiAffinity and topology spread constraints are disabled or removed.
- Resource requests and limits are sized for single-node operation. The full monitoring stack should use less than ~20% of available node memory at idle.
- Storage tiers use local PVCs by default. S3-compatible object storage is a valid upgrade path for any backend, requiring only a values change — not a structural rearchitecture.
- `helmfile apply` must be idempotent. Use `atomic: true` on all releases so failed deploys do not leave partial state.

---

## Service Inventory

### observability

| Service | Description |
|---|---|
| Grafana | Metrics, logs, and traces dashboards |
| Prometheus | Metrics collection and alerting |
| Loki | Log aggregation |
| Tempo | Distributed tracing backend |
| Alertmanager | Alert routing and grouping |

### foundation

| Service | Description |
|---|---|
| Gitea | Self-hosted Git service |
| Technitium | DNS server |

