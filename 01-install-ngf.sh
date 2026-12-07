#!/usr/bin/env bash
# =============================================================================
# 01-install-ngf.sh
# Install the Gateway API CRDs, the NGF CRDs and the NGINX Gateway Fabric
# controller (NodePort manifest, no Helm).
# Usage: ./01-install-ngf.sh            (uses NGF_VERSION, default 2.4.2)
#        NGF_VERSION=2.4.2 ./01-install-ngf.sh
# Run from a machine with kubectl access to the cluster (e.g. the master).
# =============================================================================
set -Eeuo pipefail
trap 'echo "ERROR (exit $?) at line $LINENO: $BASH_COMMAND" >&2' ERR

NGF_VERSION="${NGF_VERSION:-2.4.2}"   # pick from the compatibility table in README.md
RAW="https://raw.githubusercontent.com/nginx/nginx-gateway-fabric/v${NGF_VERSION}"

command -v kubectl >/dev/null 2>&1 || { echo "kubectl not found."; exit 1; }
kubectl version >/dev/null || { echo "kubectl cannot reach the cluster."; exit 1; }
echo "Cluster: $(kubectl version 2>/dev/null | awk '/Server Version/ {print $3}')   NGF: v${NGF_VERSION}"

echo "==> Gateway API CRDs"
kubectl kustomize "https://github.com/nginx/nginx-gateway-fabric/config/crd/gateway-api/standard?ref=v${NGF_VERSION}" \
  | kubectl apply --server-side -f -

echo "==> NGF CRDs"
kubectl apply --server-side -f "${RAW}/deploy/crds.yaml"

echo "==> NGF controller (NodePort manifest)"
kubectl apply -f "${RAW}/deploy/nodeport/deploy.yaml"

echo "==> Waiting for the controller"
kubectl rollout status deployment/nginx-gateway -n nginx-gateway --timeout=180s
kubectl wait --for=condition=Complete job/nginx-gateway-cert-generator -n nginx-gateway --timeout=120s || true

echo
kubectl get pods -n nginx-gateway
kubectl get gatewayclass
echo
echo "Next, pick ONE: ./02a-expose-nodeport.sh   or   ./02b-expose-hostport.sh <node-name>"
