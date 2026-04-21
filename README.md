# Homelab Kubernetes

Helm charts and helmfile configuration for a self-hosted homelab cluster.

## Prerequisites

- [devbox](https://www.jetify.com/devbox/) — all required tools and their versions are declared in `devbox.json`
- A secrets provisioner deployed in-cluster — secrets must be bootstrapped before deploying. See [Secrets](docs/11_secrets.md). Any mechanism works (1Password Connect, External Secrets + SOPS, `kubectl create secret`).

## Development Environment

All tools are pinned in `devbox.json`. Enter the environment:

```sh
devbox shell
```

If you use direnv, `direnv allow` in the repo root activates the devbox env automatically on every `cd`.

Available targets:

| Command | Description |
|---|---|
| `make check` | Lint and template all charts |
| `make apply` | Apply all releases (verifies secrets first) |
| `make apply-release name=<release>` | Apply a single named release |
| `make apply-component component=<name>` | Apply releases for one component |
| `make sync` | `helmfile sync` all releases |
| `make setup-namespaces` | Create k8s namespaces |
| `make verify-secrets` | Check that required secrets exist |

## Configuration

Copy the example values file and fill in your environment:

```bash
cp environments/homelab/values.example.yaml environments/homelab/values.yaml
# edit environments/homelab/values.yaml
```

| Field | Description | Example |
|---|---|---|
| `global.domain.base` | Base domain for all services | `homelab.example.com` |
| `global.certs.acme.resolver` | Traefik ACME cert resolver name for TLS on IngressRoutes | `cloudflare` |

## Validating

Run all lints and a full template render before deploying:

```bash
make check
```

`make check` runs in order:
1. `helmfile repos` — sync Helm repositories
2. `helm lint` — syntax check all local charts
3. `helmfile lint` — validate values against external chart schemas
4. `helmfile template` — full manifest render (catches remaining template errors)

## Deploying

### First-time setup

```bash
# 1. Create namespaces
make setup-namespaces

# 2. Pre-provision all required secrets (see docs/11_secrets.md)

# 3. Deploy
make apply
```

### Subsequent deployments

```bash
make apply
```

### Upgrades

To sync all releases to their latest configured versions:

```bash
make sync
```

## Accessing Services Locally

[Telepresence](https://www.telepresence.io/) bridges your local machine into the cluster network, making all cluster-internal DNS names reachable directly.

The `traffic-manager` is managed separately from Helmfile. Install it once into the cluster:

```sh
helm install --create-namespace --namespace ambassador traffic-manager \
  oci://ghcr.io/telepresenceio/telepresence-oss
```

### Connect / disconnect

```sh
telepresence connect   # bridge local → cluster
telepresence quit      # tear down bridge
```

### Reaching services

Once connected, use full cluster DNS names:

```sh
# Prometheus
curl http://prometheus-server.observability.svc.cluster.local:80

# Loki
curl http://loki.observability.svc.cluster.local:3100/ready

# Tempo
curl http://tempo.observability.svc.cluster.local:3100/ready
```

For the ACME + split-horizon DNS setup, services are also reachable via their public hostnames (e.g. `https://grafana.homelab.example.com`) once split-horizon DNS is configured. See [Ingress & TLS](docs/12_ingress.md) for details.
