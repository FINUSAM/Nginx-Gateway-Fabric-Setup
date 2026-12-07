# NGINX Gateway Fabric Setup

Install **NGINX Gateway Fabric (NGF)** on a self-managed (bare-metal or VM) Kubernetes cluster from plain manifests, without Helm, and route traffic to apps by hostname and path with Gateway API `HTTPRoute`s. NGF is the Gateway API replacement for the retired `ingress-nginx` controller.

There is no cloud load balancer on bare metal, so you choose how traffic gets in:

- **Option A – NodePort:** a fixed port (default 30443) that **every** node answers on. Simplest; put your own load balancer or API gateway in front.
- **Option B – HostPort / hostNetwork:** NGINX runs on **one chosen node** and answers on that node's **port 80**. No high port, but that node is a single entry point.

| Script | What it does |
| --- | --- |
| `01-install-ngf.sh` | Installs the Gateway API CRDs, the NGF CRDs and the NGF controller (`nodeport` manifest), and waits until it is ready |
| `02a-expose-nodeport.sh [port]` | Option A: fixed NodePort, `externalTrafficPolicy: Cluster` |
| `02b-expose-hostport.sh <node> [--host-network] [--control-plane]` | Option B: pins NGINX to one node, opens port 80 there with `hostPort` (or `hostNetwork`), and switches the Service to `ClusterIP` |
| `03-create-gateway.sh` | Creates the `Gateway` (HTTP on port 80, routes from all namespaces) and waits for it to be programmed |
| `04-uninstall.sh` | Removes the Gateway, the controller and the NGF CRDs (asks first) |
| `examples/app-routes.yaml` | Two `HTTPRoute`s: one hostname, split by path, one with a prefix rewrite |

Run all scripts from a machine with `kubectl` access to the cluster.

## 1. Pick a version

NGF releases support different Kubernetes versions. Check your server version with `kubectl version`.

| NGF | Gateway API | Kubernetes | NGINX OSS |
| --- | --- | --- | --- |
| 2.8.0 | 1.6.3 | 1.32+ | 1.31.7 |
| 2.7.2 | 1.6.1 | 1.32+ | 1.31.6 |
| 2.6.8 | 1.5.1 | 1.31+ | 1.31.3 |
| 2.5.1 | 1.5.1 | 1.31+ | 1.29.7 |
| **2.4.2** (default) | 1.4.1 | 1.25+ | 1.29.5 |
| 2.3.0 | 1.4.1 | 1.25+ | 1.29.3 |

Latest: [technical specifications](https://docs.nginx.com/nginx-gateway-fabric/overview/technical-specifications/) and [releases](https://github.com/nginx/nginx-gateway-fabric/releases). Set it with `export NGF_VERSION=<version>` before running the scripts.

## 2. Install

```bash
git clone <this-repo-url>
cd Nginx-Gateway-Fabric-Setup
chmod +x *.sh
export NGF_VERSION=2.4.2

./01-install-ngf.sh

# Option A
./02a-expose-nodeport.sh 30443
# or Option B
./02b-expose-hostport.sh <node-name>                  # hostPort
./02b-expose-hostport.sh <node-name> --host-network   # hostNetwork
#   add --control-plane if <node-name> is the master

./03-create-gateway.sh
```

Open the port in your node firewall or security group: **30443 on every node** (A), or **80 on the chosen node** (B).

## 3. Expose your apps

Edit `examples/app-routes.yaml` (hostname, namespace, Service names, ports), then:

```bash
kubectl apply -f examples/app-routes.yaml
kubectl get httproute -A
kubectl describe httproute api-service -n demo    # want Accepted=True, ResolvedRefs=True
```

Rules of thumb:

- Keep each `HTTPRoute` in the **same namespace as its Service**. For another namespace, add a `ReferenceGrant` in the Service's namespace.
- `backendRefs.port` is the Service's `port`, not the container's `targetPort`.
- NGF passes the path to the app unchanged unless a `URLRewrite` filter strips it.
- When two routes share a hostname, the **longer path wins**.

## 4. Test

Until DNS points at the cluster, send the `Host` header yourself:

```bash
# Option A (any node IP)
curl -H "Host: app.example.com" http://<node-ip>:30443/api/health
# Option B (the chosen node's IP)
curl -H "Host: app.example.com" http://<gateway-node-ip>/
```

### Behind another API gateway or load balancer

If something like Kong, HAProxy or a cloud load balancer sends traffic to NGF, it must keep the **original `Host` header**. In Kong, for example, set the service URL to `http://<node-ip>:30443` and `preserve_host: true` on the route. Without it, NGF sees the IP as the host, no `HTTPRoute` matches, and you get **404**.

## Upgrade

`kubectl apply` doesn't remove resources a newer version dropped, so diff first. The cert-generator Job can't be changed in place.

```bash
export NGF_VERSION=<new-version>
kubectl kustomize "https://github.com/nginx/nginx-gateway-fabric/config/crd/gateway-api/standard?ref=v${NGF_VERSION}" | kubectl apply --server-side -f -
kubectl apply --server-side -f "https://raw.githubusercontent.com/nginx/nginx-gateway-fabric/v${NGF_VERSION}/deploy/crds.yaml"
kubectl delete job nginx-gateway-cert-generator -n nginx-gateway --ignore-not-found
kubectl diff  -f "https://raw.githubusercontent.com/nginx/nginx-gateway-fabric/v${NGF_VERSION}/deploy/nodeport/deploy.yaml"   # review
kubectl apply -f "https://raw.githubusercontent.com/nginx/nginx-gateway-fabric/v${NGF_VERSION}/deploy/nodeport/deploy.yaml"
```

Then re-run your `02a` or `02b` script if the apply reset the `NginxProxy`.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Service shows a random NodePort, not 30443 | `02a` didn't apply, or the GatewayClass uses another `NginxProxy` | Re-run `02a`; `kubectl get nginxproxies -A` |
| 404 from NGINX | Route not accepted, or hostname/path doesn't match | `kubectl describe httproute ...`; check the `Host` header |
| Hang / connection refused | Firewall, or (Option B) wrong node IP | Open the port; only the chosen node answers in Option B |
| NGINX pod `Pending` on the master | Control-plane taint | Re-run `02b` with `--control-plane` |
| `ss -tlnp` doesn't show port 80 (Option B, hostPort) | hostPort works through iptables NAT, not a socket | `sudo iptables-save -t nat \| grep 'dport 80'` |
| hostNetwork pod won't start | Port 80 already used on the node | Free it; `kubectl describe pod -n nginx-gateway <pod>` |

## Notes

- Upstream docs: https://docs.nginx.com/nginx-gateway-fabric/
