.PHONY: check apply apply-release apply-component destroy-component sync setup-namespaces verify-secrets

check:
	helmfile -e homelab repos
	helm lint ./charts/technitium
	helm lint ./charts/homepage
	helm lint ./charts/ingressroute
	helmfile -e homelab lint
	helmfile -e homelab template > /dev/null

apply: verify-secrets
	helmfile -e homelab apply

apply-release: verify-secrets
	@test -n "$(name)" || (echo "Usage: make apply-release name=<release>"; exit 1)
	helmfile -e homelab --selector name=$(name) apply

apply-component: verify-secrets
	@test -n "$(component)" || (echo "Usage: make apply-component component=<name>"; exit 1)
	helmfile -e homelab --selector component=$(component) apply

destroy-component:
	@test -n "$(component)" || (echo "Usage: make destroy-component component=<name>"; exit 1)
	helmfile -e homelab --selector component=$(component) destroy

sync:
	helmfile -e homelab sync

setup-namespaces:
	for ns in security foundation observability apps; do \
		kubectl create namespace $$ns --dry-run=client -o yaml | kubectl apply -f -; \
	done

verify-secrets:
	scripts/verify-secrets.sh
