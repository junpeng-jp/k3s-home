# Observability Namespace

This document covers the observability stack: its releases, the telemetry collection topology, and how application workloads onboard their signals. For the principles behind these choices, see [SOLUTION.md](./SOLUTION.md).

---

## Release Inventory

All observability releases live in the `observability` namespace.

| Release | Chart | Purpose |
|---|---|---|
| `prometheus` | `prometheus-community/prometheus` | Remote-write receiver + TSDB; local PVC storage |
| `k8s-monitoring` | `grafana-official/k8s-monitoring` | Unified telemetry collector (Alloy) |
| `loki` | `grafana-community/loki` | Log storage backend |
| `tempo` | `grafana-community/tempo` | Trace storage backend |
| `alertmanager` | `prometheus-community/alertmanager` | Alert routing and deduplication |
| `grafana` | `grafana-community/grafana` | Unified visualization frontend — the only externally exposed service |
| `observability-routes` | `charts/ingressroute` | Localhost-only IngressRoutes for backend services |

---

## k8s-monitoring — Unified Telemetry Collector

The `grafana/k8s-monitoring` chart manages Grafana Alloy in a multi-collector topology. Each collector is sized and deployed for its specific workload:

| Collector | Kind | Responsibility |
|---|---|---|
| `alloy-metrics` | StatefulSet | Scrapes kube-state-metrics, cAdvisor, node-exporter; sends via `prometheus.remote_write` |
| `alloy-podlogs` | DaemonSet | Reads pod logs from the Kubernetes API (`loki.source.kubernetes`); forwards to Loki |
| `alloy-singleton` | Deployment | Collects Kubernetes API events; one replica only |
| `alloy-otlp` | Deployment | Accepts OTLP gRPC (:4317) and HTTP (:4318) from instrumented applications |

`k8s-monitoring` also manages `node-exporter` and `kube-state-metrics` as internal sub-chart telemetry services — they are not separate helmfile releases.

### The Prometheus Relationship

Prometheus's own `scrape_configs` are empty. `alloy-metrics` owns all scraping and pushes results via `prometheus.remote_write`. Prometheus operates as a pure remote-write receiver + TSDB; it pulls nothing itself. The `--web.enable-remote-write-receiver` flag is set in `values/prometheus/values.homelab.yaml.gotmpl`.

### Annotation Autodiscovery

Pods and services annotated with `prometheus.io/scrape: "true"` are automatically enrolled for metrics scraping by `alloy-metrics`. Port and path are controlled via `prometheus.io/port` and `prometheus.io/path`.

### Full Pipeline Topology

```
Instrumented apps                 Host (K3s node)
        │                               │
        │  OTLP gRPC (:4317)            │  node-exporter  :9100
        │  OTLP HTTP (:4318)            │  kube-state-metrics  :8080
        ▼                               ▼
┌───────────────────────────────────────────────────────────┐
│  alloy-otlp      (OTLP → traces/metrics/logs)             │
│  alloy-podlogs   (Kubernetes API → pod logs)              │
│  alloy-metrics   (scrape → node + cluster metrics)        │
│  alloy-singleton (Kubernetes API → cluster events)        │
│                                                           │
│  → Tempo  :4317         (traces)                          │
│  → Loki   :3100         (logs + events)                   │
│  → Prometheus /api/v1/write  (metrics)                    │
└───────────────────────────────────────────────────────────┘
                    k8s-monitoring (grafana-official/k8s-monitoring)
```

---

## Dashboards

Dashboards are provisioned via the Grafana chart's built-in `dashboards:` values — each entry specifies a `gnetId` and `revision` to pull from grafana.com at startup. The Grafana sidecar is disabled (`sidecar.dashboards.enabled: false`). The full list of provisioned dashboards is in `values/grafana/values.homelab.yaml.gotmpl`.

---

## App Onboarding

The k8s-monitoring chart handles signal ingestion automatically. Adding a new app's telemetry requires only pod/service annotations or a pointed OTLP exporter — no Alloy River config edits, no scrape config changes.

### Metrics

Annotate the pod or service:

```yaml
metadata:
  annotations:
    prometheus.io/scrape: "true"
    prometheus.io/port: "8080"       # optional — defaults to first container port
    prometheus.io/path: "/metrics"   # optional — defaults to /metrics
```

`alloy-metrics` discovers and scrapes the endpoint automatically on the next scrape cycle.

### Logs

No configuration needed. `alloy-logs` reads logs for all pods via the Kubernetes API (`pods/log` subresource). Logs are tagged with `pod`, `namespace`, `container`, and `cluster` labels automatically. No host filesystem mounts are required — fully rootless.

### Traces

Applications send OTLP traces to the `alloy-otlp` endpoints:

- gRPC: `alloy-otlp.observability.svc.cluster.local:4317`
- HTTP: `alloy-otlp.observability.svc.cluster.local:4318`

No additional configuration required. Traces are forwarded to Tempo automatically.
