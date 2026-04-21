# OIDC & Identity (Planned)

This document describes the intended identity and authentication architecture for this stack. For the principles behind these choices, see [SOLUTION.md](./SOLUTION.md).

---

## Intended Setup

The planned identity stack is **LLDAP + Authelia**:

- **[LLDAP](https://github.com/lldap/lldap)** — a lightweight LDAP server that exposes a simple web UI for user and group management. It serves as the user directory, providing a single place to manage identities across all services.
- **[Authelia](https://www.authelia.com/)** — an authentication and authorization server that sits in front of protected services. It provides OIDC (OpenID Connect) and acts as a Traefik forward-auth middleware, enabling SSO across the stack.

Together, LLDAP backs Authelia's user directory, and Authelia exposes an OIDC provider that services in this stack can delegate authentication to.

---

## Scope

When implemented, this will cover:

- Grafana — delegate login to Authelia's OIDC provider instead of local admin credentials.
- Gitea — same pattern via OIDC.
- Any future service that supports OIDC or forward-auth.

Services that expose localhost-only routes (see [Ingress & TLS](./12_ingress.md)) are out of scope — those are implicitly protected by requiring node access.

---

## Integration Points

- Authelia will be configured as a Traefik forward-auth middleware. IngressRoutes for protected services will reference it via a `middlewares:` entry — a values-only change per service.
- LLDAP credentials and Authelia session secrets will follow the existing `existingSecret` pattern — see [Secrets](./11_secrets.md).
- Both services will run rootless with the standard security posture — see [Security Contexts](./60_security.md).
