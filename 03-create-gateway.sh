#!/usr/bin/env bash
# =============================================================================
# 03-create-gateway.sh
# Create the Gateway (HTTP listener on port 80, routes allowed from every
# namespace). NGF then starts the NGINX data plane pod and its Service.
# Usage: ./03-create-gateway.sh
# =============================================================================
set -Eeuo pipefail
trap 'echo "ERROR (exit $?) at line $LINENO: $BASH_COMMAND" >&2' ERR

kubectl apply -f - <<'EOF'
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: gateway
  namespace: nginx-gateway
spec:
  gatewayClassName: nginx
  listeners:
    - name: http
      port: 80
      protocol: HTTP
      allowedRoutes:
        namespaces:
          from: All
EOF

echo "==> Waiting for the Gateway to be programmed"
kubectl wait --for=condition=Programmed gateway/gateway -n nginx-gateway --timeout=180s

echo
kubectl get gateway -n nginx-gateway
kubectl get svc -n nginx-gateway
kubectl get pods -n nginx-gateway -o wide
echo
echo "Next: add HTTPRoutes for your apps (see examples/app-routes.yaml)."
