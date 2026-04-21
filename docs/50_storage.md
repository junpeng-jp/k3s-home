# Storage & Resource Sizing

This document covers how observability backends persist data and the resource sizing strategy applied across the stack. For the principles behind these choices, see [SOLUTION.md](./SOLUTION.md).

---

## Storage Strategy

All signal backends persist data to PersistentVolumeClaims on the cluster node. This is the default strategy for single-node operation — no object storage is required.

Each backend runs in its simplest monolithic configuration:

- **Prometheus** — local TSDB. Remote-write is enabled so `alloy-metrics` can push metrics directly; see [Observability Namespace](./40_observability.md) for the full pipeline topology.
- **Loki** — monolithic mode with the `filesystem` object store. No distributed components or external object storage required.
- **Tempo** — local backend with WAL on a PVC.

PVC sizes and retention settings are configured per-backend in the respective files under `values/`.

---

## S3-Compatible Object Storage (Planned)

S3-compatible object storage is the intended future backend for long-term signal retention. All three backends (Prometheus via Thanos or remote-write, Loki, Tempo) have first-class S3 support and can be switched via a values-only change — no structural rearchitecture required.

When this is implemented, each backend will need:
1. An S3 bucket (or compatible endpoint — e.g. MinIO, Cloudflare R2) provisioned outside this stack.
2. Credentials provided via an `existingSecret` reference in the relevant per-release values file.
3. The storage backend key updated from `filesystem`/`local` to `s3` (or equivalent) in that values file.

The local PVC strategy remains the default until this is implemented.

---

## Resource Sizing Strategy

All components are sized for single-node operation. The full monitoring stack should not consume more than ~20% of available node memory at idle. HA is disabled — every component runs at `replicas: 1`.

CPU requests and limits are intentionally not set. On a single node the scheduler has nothing to balance against, and CPU throttling from aggressive limits adds latency without benefit.

Memory requests and limits are set per-component in the respective files under `values/`. These are starting points — increase a limit when a component is regularly hitting it, not pre-emptively.
