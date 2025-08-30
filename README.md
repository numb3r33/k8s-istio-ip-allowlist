# Kubernetes + Istio: IP-allowlisted access to a single model (Kind local demo)

This mini-project shows **from first principles** how to expose exactly one HTTP endpoint
(e.g., `POST /v1/predict` for a “model”) only to **specific client IPs**, using **Istio**’s
Ingress Gateway + `AuthorizationPolicy` (L7), and `VirtualService` for routing.

It runs locally on **kind**.

---

## Why this exists

Kubernetes Services (L4) expose ports but don’t understand HTTP semantics (host, path, method).
Istio adds an **L7 edge (Envoy)** to read HTTP, enforce **policies by host/path/method/IP**, and route
to your internal Service. This repo includes a trivial “model” (http-echo) and two client pods
(`client-allowed` and `client-denied`) so you can prove the policy works (200 vs 403).

---

## Architecture (mental model)

```
Internet or In-Cluster Clients
         │  TCP:80
         ▼
[Istio Ingress Gateway (Envoy)]  ← L7: reads Host/path/method and peer IP
    ├─ AuthorizationPolicy (ALLOW only: ipBlocks ∧ Host ∧ path ∧ method)
    └─ VirtualService (Host/path → model-svc)
                              ▼
                    Service (ClusterIP, L4)
                              ▼
                           Pods (model)
```

### Dependency diagram (what references what)

```
Gateway(edge) ──(selects)──> istio-ingressgateway (by label `istio: ingressgateway`)
VirtualService(model) ──(hosts/gateways)──> Gateway(edge)
VirtualService(model) ──(route.to)──> Service(model-svc)
Service(model-svc) ──(selector)──> Pods(label app=model)

AuthorizationPolicy(edge-allowlist, ns=istio-system)
  └─ selector.matchLabels: istio=ingressgateway  (binds to the ingress gateway pods)
  └─ rules.to.operation.hosts: model.localtest.me
  └─ rules.from.source.ipBlocks: <CIDR of allowed client>
```

---

## Prerequisites

- macOS/Linux
- `kubectl` v1.27+
- `kind` v0.20+
- `istioctl` (Istio 1.20+ recommended)
- `curl`

---

## Quickstart (local, Kind)

1) Create a cluster and install Istio (demo profile has an ingress gateway by default):
```bash
make kind-up
make istio
```

2) Deploy the demo app, service, gateway, virtualservice, and client pods:
```bash
make deploy
```

3) Port-forward the Istio ingress to localhost:8080 (simple & reliable on Kind):
```bash
make port-forward
```

4) Smoke test (no policy yet; all clients succeed):
```bash
# from your laptop
curl -s -H 'Host: model.localtest.me' http://localhost:8080/v1/predict
```

5) Enforce IP allowlist at **L7** (AuthorizationPolicy on the gateway). The following command
auto-detects the IP of the `client-allowed` pod and allows only that /32:
```bash
make allowlist-local
```

6) Now **prove** it works:
```bash
# Allowed client (in-cluster pod)
make test-allowed

# Denied client (in-cluster pod)
make test-denied

# From your laptop (not in the allowlist unless you added your NAT /32)
curl -i -H 'Host: model.localtest.me' http://localhost:8080/v1/predict
# Expect 403 unless you change ipBlocks to include your client
```

To remove/replace the allowlist rule:
```bash
kubectl -n istio-system delete authorizationpolicy edge-allowlist || true
# Then re-run make allowlist-local or generate a policy with your desired CIDR(s).
```

---

## Files & Layout

```
k8s-istio-ip-allowlist-kind/
├─ README.md
├─ Makefile
├─ kustomization.yaml
├─ namespace.yaml
├─ app/
│  ├─ deploy.yaml
│  └─ service.yaml
├─ istio/
│  ├─ gateway.yaml
│  ├─ virtualservice.yaml
│  └─ authz-allowlist.tmpl.yaml
├─ tools/
│  └─ clients.yaml
├─ scripts/
│  └─ generate-authz.sh
└─ LICENSE
```

---

## What to learn (first principles)

- **L4 vs L7**: Service/NodePort/LoadBalancer = L4; Gateway+VirtualService = L7 routing; AuthorizationPolicy = L7/L4 policy.
- **Stable addressing**: Clients hit a **Service**, which load-balances to changing Pod IPs.
- **Default deny with ALLOW**: When you add an `action: ALLOW` policy for the gateway, only matching traffic is permitted.
- **Defense-in-depth**: In cloud, also add `loadBalancerSourceRanges` (L4) on the LB Service.

---

## Exercises (do these for mastery)

1. Change the `ipBlocks` to the `client-denied` Pod IP; confirm the access flips.
2. Narrow the policy to **only** `methods: ["POST"]`; verify `GET` is 403.
3. Add another path `/healthz` to the VirtualService but **do not** include it in `paths` of the policy—confirm it’s blocked.
4. Add a second host (e.g., `shadow.localtest.me`) that routes to the same service; update policy accordingly.
5. Replace http-echo with your own microservice (Flask/FastAPI) and keep the same edge config.
6. Add mTLS (DestinationRule + PeerAuthentication) and explain where encryption terminates.

---

## Clean up

```bash
make kind-down
```

MIT License © You
