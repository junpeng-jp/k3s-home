#!/usr/bin/env bash
# Verifies all required Kubernetes secrets exist and have non-empty values.
# Exit code: 0 = all secrets OK, 1 = one or more missing or empty.

set -euo pipefail

ERRORS=0

check_secret() {
  local namespace="$1"
  local secret="$2"
  shift 2
  local keys=("$@")

  if ! kubectl get secret "$secret" -n "$namespace" &>/dev/null; then
    echo "MISSING  secret/$secret  (namespace: $namespace)"
    ERRORS=$((ERRORS + 1))
    return
  fi

  for key in "${keys[@]}"; do
    local value
    value=$(kubectl get secret "$secret" -n "$namespace" \
      -o jsonpath="{.data['$(echo "$key" | sed "s/\./\\\\./g")']}" 2>/dev/null || true)
    if [ -z "$value" ]; then
      echo "EMPTY    secret/$secret[$key]  (namespace: $namespace)"
      ERRORS=$((ERRORS + 1))
    fi
  done
}

echo "Verifying required Kubernetes secrets..."
echo

# kube-system namespace
check_secret kube-system traefik-dashboard-auth \
  users

# observability namespace
check_secret observability grafana-admin \
  admin-user admin-password

# foundation namespace
check_secret foundation gitea-admin \
  username password email

check_secret foundation gitea-db \
  password

check_secret foundation gitea-valkey \
  password

# apps namespace
check_secret apps homepage-secrets \
  HOMEPAGE_VAR_GITEA_API_KEY \
  HOMEPAGE_VAR_GRAFANA_USERNAME \
  HOMEPAGE_VAR_GRAFANA_PASSWORD \
  HOMEPAGE_VAR_TECHNITIUM_API_KEY

echo
if [ "$ERRORS" -gt 0 ]; then
  echo "FAILED: $ERRORS secret check(s) did not pass. Create the missing secrets before deploying."
  exit 1
else
  echo "OK: all required secrets are present and non-empty."
fi
