#!/usr/bin/env bash
# =============================================================================
# 02b-expose-hostport.sh
# Option B: run NGINX on ONE chosen node and answer on that node's port 80.
# Usage: ./02b-expose-hostport.sh <node-name> [--host-network] [--control-plane]
#   --host-network   bind NGINX directly to the node's network (instead of hostPort)
#   --control-plane  allow scheduling on a control-plane node (adds a toleration)
#   <node-name> is the NAME column of: kubectl get nodes -o wide
# =============================================================================
set -Eeuo pipefail
trap 'echo "ERROR (exit $?) at line $LINENO: $BASH_COMMAND" >&2' ERR

GW_NODE="${1:-}"
shift || true
HOST_NETWORK=false
CONTROL_PLANE=false
for a in "$@"; do
  case "$a" in
    --host-network)  HOST_NETWORK=true ;;
    --control-plane) CONTROL_PLANE=true ;;
    *) echo "Unknown option: $a"; exit 1 ;;
  esac
done

[[ -n "$GW_NODE" ]] || { echo "Usage: $0 <node-name> [--host-network] [--control-plane]"; kubectl get nodes -o wide; exit 1; }
kubectl get node "$GW_NODE" >/dev/null || { echo "Node '$GW_NODE' not found."; exit 1; }
kubectl get nginxproxy nginx-gateway-proxy-config -n nginx-gateway >/dev/null \
  || { echo "NginxProxy not found. Run 01-install-ngf.sh first."; exit 1; }

TOLERATION=""
$CONTROL_PLANE && TOLERATION=",\"tolerations\":[{\"key\":\"node-role.kubernetes.io/control-plane\",\"operator\":\"Exists\",\"effect\":\"NoSchedule\"}]"
POD="\"pod\":{\"nodeSelector\":{\"kubernetes.io/hostname\":\"${GW_NODE}\"}${TOLERATION}}"
SERVICE="\"service\":{\"type\":\"ClusterIP\",\"externalTrafficPolicy\":null,\"nodePorts\":null}"

if $HOST_NETWORK; then
  PATCHES="\"patches\":[{\"type\":\"JSONPatch\",\"value\":[{\"op\":\"add\",\"path\":\"/spec/template/spec/hostNetwork\",\"value\":true},{\"op\":\"add\",\"path\":\"/spec/template/spec/dnsPolicy\",\"value\":\"ClusterFirstWithHostNet\"}]}]"
  DEPLOYMENT="\"deployment\":{${POD},${PATCHES}}"
else
  DEPLOYMENT="\"deployment\":{\"container\":{\"hostPorts\":[{\"port\":80,\"containerPort\":80}]},${POD}}"
fi

kubectl patch nginxproxy nginx-gateway-proxy-config -n nginx-gateway --type merge -p \
  "{\"spec\":{\"kubernetes\":{${SERVICE},${DEPLOYMENT}}}}"

GW_IP="$(kubectl get node "$GW_NODE" -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}')"
echo
echo "NGINX will run on ${GW_NODE} (${GW_IP}) and answer on port 80 ($($HOST_NETWORK && echo hostNetwork || echo hostPort))."
echo "Next: ./03-create-gateway.sh   then open TCP 80 on ${GW_NODE}'s firewall."
