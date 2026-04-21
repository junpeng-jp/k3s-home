# Security

This document covers the user registry, default security posture, and how per-release files apply security contexts. For the principles behind these choices, see [SOLUTION.md](./SOLUTION.md).

---

## User Registry

Every service that runs a persistent process gets a named identity in the environment values file. This is the single place UIDs and GIDs are declared — per-release files reference them by name rather than hardcoding numbers.

```yaml
# environments/homelab/values.yaml

global:
  users:
    grafana:
      uid: ...
      gid: ...
    loki:
      uid: ...
      gid: ...
    # one entry per service
```

Each service gets a unique UID/GID pair. Adding a new service requires a new entry that does not conflict with any existing one.

---

## Default Posture

Every workload runs with the most restrictive security context Kubernetes supports unless a specific host-access requirement forces an exception:

- Non-root process (`runAsNonRoot: true`, UID/GID from the user registry).
- Read-only root filesystem (`readOnlyRootFilesystem: true`). Temporary writes go to ephemeral `emptyDir` volumes.
- All Linux capabilities dropped (`drop: ["ALL"]`), privilege escalation denied (`allowPrivilegeEscalation: false`).
- `seccompProfile: RuntimeDefault` applied where the upstream chart supports it.

---

## Applying a User Profile in a Per-Release File

Each upstream chart uses different keys for pod-level vs. container-level security context. The per-release `.gotmpl` file looks up the service's user profile and maps it to whatever the chart natively expects:

```yaml
# values/grafana/values.homelab.yaml.gotmpl
{{- $userProfile := index .Values.global.users "grafana" }}

podSecurityContext:
  runAsNonRoot: true
  runAsUser: {{ $userProfile.uid }}
  runAsGroup: {{ $userProfile.gid }}
  fsGroup: {{ $userProfile.gid }}
  seccompProfile:
    type: RuntimeDefault

containerSecurityContext:
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities:
    drop: ["ALL"]
```

UID and GID always come from `global.users.<service>`. No identity or security policy is hardcoded in per-release files.

---

## Privileged Exception — k8s-monitoring

The `node-exporter` telemetry service within `k8s-monitoring` runs as a DaemonSet with `hostPID: true`, `hostNetwork: true`, and read-only host filesystem mounts (`/proc`, `/sys`, `/`) to expose OS-level metrics: CPU per-core, disk I/O, network interface stats, memory pressure. Without these, only container-level cAdvisor metrics are available from kubelet.

**Accepted trade-off:** the DaemonSet runs as root but has no write access to any host path. All capabilities are dropped, filesystem access is read-only, and privilege escalation is denied. This is the minimum privilege necessary for the metrics it provides.

All other components managed by `k8s-monitoring` (Alloy collectors, kube-state-metrics) run fully rootless.

---

## Privileged Exception — Gitea init container

The Gitea release includes a `preExtraInitContainers` init container that runs as root (`runAsUser: 0`) to `chown` the data volume before the main container starts. This is required because K3s `local-path` PVCs are provisioned with root ownership, and Gitea's rootless container cannot write to them without the ownership fix.

**Accepted trade-off:** the init container runs as root with no capabilities added beyond the default, and exits immediately after the `chown`. The main Gitea container runs rootless for the lifetime of the pod. This pattern is standard for rootless workloads on host-path storage.
