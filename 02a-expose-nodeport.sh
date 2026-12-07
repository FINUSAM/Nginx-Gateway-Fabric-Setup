#!/usr/bin/env bash
# =============================================================================
# 02a-expose-nodeport.sh
# Option A: expose NGINX on a FIXED NodePort that every node answers on.
# Usage: ./02a-expose-nodeport.sh [nodeport]     (default: 30443)
# =============================================================================
set -Eeuo pipefail
trap 'echo "ERROR (exit $?) at line $LINENO: $BASH_COMMAND" >&2' ERR

NODEPORT="${1:-30443}"
LISTENER_PORT=80     # must match the Gateway listener in 03-create-gateway.sh

(( NODEPORT >= 30000 && NODEPORT <= 32767 )) || { echo "NodePort must be 30000-32767."; exit 1; }
kubectl get nginxproxy nginx-gateway-proxy-config -n nginx-gateway >/dev/null \
  || { echo "NginxProxy not found. Run 01-install-ngf.sh first."; exit 1; }

# externalTrafficPolicy Cluster: every node answers, not only the one running NGINX
kubectl patch nginxproxy nginx-gateway-proxy-config -n nginx-gateway --type merge -p \
  "{\"spec\":{\"kubernetes\":{\"service\":{\"type\":\"NodePort\",\"externalTrafficPolicy\":\"Cluster\",\"nodePorts\":[{\"port\":${NODEPORT},\"listenerPort\":${LISTENER_PORT}}]}}}}"

echo
echo "NginxProxy set to NodePort ${NODEPORT} -> listener ${LISTENER_PORT}."
echo "Next: ./03-create-gateway.sh   then open TCP ${NODEPORT} on your nodes' firewall."
