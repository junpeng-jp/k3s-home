# Secrets

This document covers the secret contract each release expects and how to provision them. For the principles behind these choices, see [SOLUTION.md](./SOLUTION.md).

All required Kubernetes secrets must exist in their target namespaces **before** deploying the stack. Every release uses the `existingSecret` pattern — credentials are never stored in values files or Git.

How you create these secrets is your choice. Common approaches:

- `kubectl create secret generic` for manual provisioning
- [1Password Operator](https://developer.1password.com/docs/k8s/k8s-operator/) via `OnePasswordItem` CRDs
- [External Secrets Operator](https://external-secrets.io/) backed by any secrets manager
- [SOPS](https://github.com/getsops/sops) + [helm-secrets](https://github.com/jkroepke/helm-secrets) for GitOps-encrypted secrets

---

## Secret Inventory

Each row is a Kubernetes `v1/Secret` that must exist before the stack is deployed. The **Keys** column lists the exact key names the consuming pods expect.

| K8s Secret Name | Namespace | Keys | Pod consumers |
|---|---|---|---|
| `traefik-dashboard-auth` | `kube-system` | `users` | Traefik dashboard `dashboard-auth` Middleware |
| `grafana-admin` | `observability` | `admin-user`, `admin-password` | Grafana |
| `gitea-admin` | `foundation` | `username`, `password`, `email` | Gitea |
| `gitea-db` | `foundation` | `password` | Gitea, PostgreSQL |
| `gitea-valkey` | `foundation` | `password` | Gitea, Valkey |
| `homepage-secrets` | `apps` | `HOMEPAGE_VAR_GITEA_API_KEY`, `HOMEPAGE_VAR_GRAFANA_USERNAME`, `HOMEPAGE_VAR_GRAFANA_PASSWORD`, `HOMEPAGE_VAR_TECHNITIUM_API_KEY` | Homepage |

---

## Secret Details

### `traefik-dashboard-auth`

| Key | Description |
|---|---|
| `users` | One or more htpasswd-formatted credentials, newline-separated (e.g. `admin:$apr1$...`) |

> Generate with `htpasswd -nb <user> <password>`. The Traefik `basicAuth` middleware reads this key directly.

### `grafana-admin`

| Key | Description |
|---|---|
| `admin-user` | Grafana admin username |
| `admin-password` | Grafana admin password |

> Key names must be `admin-user` and `admin-password` to match the Grafana chart's `admin.existingSecret` expectations.

### `gitea-admin`

| Key | Description |
|---|---|
| `username` | Initial admin username |
| `password` | Initial admin password |
| `email` | Initial admin email |

### `gitea-db`

| Key | Description |
|---|---|
| `password` | PostgreSQL password for the `gitea` user |

### `gitea-valkey`

| Key | Description |
|---|---|
| `password` | Valkey (Redis-compatible) authentication password |

### `homepage-secrets`

| Key | Description |
|---|---|
| `HOMEPAGE_VAR_GITEA_API_KEY` | Gitea API token used by the homepage Gitea widget |
| `HOMEPAGE_VAR_GRAFANA_USERNAME` | Grafana username for the homepage Grafana widget |
| `HOMEPAGE_VAR_GRAFANA_PASSWORD` | Grafana password for the homepage Grafana widget |
| `HOMEPAGE_VAR_TECHNITIUM_API_KEY` | Technitium API key for the homepage Technitium widget |

> Key names must use the `HOMEPAGE_VAR_` prefix — homepage mounts this secret via `envFrom` and interpolates `{{HOMEPAGE_VAR_*}}` placeholders in IngressRoute annotations at runtime.

