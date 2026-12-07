#!/usr/bin/env bash
# =============================================================================
# 04-uninstall.sh
# Remove the Gateway, the NGF controller and the NGF CRDs.
# Your HTTPRoutes are listed first; delete them yourself before running this.
# The Gateway API CRDs are left in place (other tools may use them).
# Usage: NGF_VERSION=2.4.2 ./04-uninstall.sh
# =============================================================================
set -Eeuo pipefail
trap 'echo "ERROR (exit $?) at line $LINENO: $BASH_COMMAND" >&2' ERR

NGF_VERSION="${NGF_VERSION:-2.4.2}"   # must be the version you installed
RAW="https://raw.githubusercontent.com/nginx/nginx-gateway-fabric/v${NGF_VERSION}"

echo "HTTPRoutes still in the cluster:"
kubectl get httproute -A 2>/dev/null || true
echo
read -rp "Remove NGF v${NGF_VERSION} (Gateway, controller, NGF CRDs)? [y/N] " ans
[[ "$ans" =~ ^[Yy]$ ]] || { echo "Cancelled."; exit 0; }

# Lets NGF remove the data plane first
kubectl delete gateway gateway -n nginx-gateway --ignore-not-found
# Also deletes the nginx-gateway namespace
kubectl delete -f "${RAW}/deploy/nodeport/deploy.yaml" --ignore-not-found
# Removes all NGF policy objects
kubectl delete -f "${RAW}/deploy/crds.yaml" --ignore-not-found

echo
echo "Done. Gateway API CRDs were kept. Remove them only if nothing else uses them:"
echo "  kubectl kustomize \"https://github.com/nginx/nginx-gateway-fabric/config/crd/gateway-api/standard?ref=v${NGF_VERSION}\" | kubectl delete -f -"
