# Sample application

The workload the troubleshooting agent investigates. Deployed into the kind
cluster (Component 1).

## Services

| Workload | Image / role | Notes |
|---|---|---|
| `storefront` | `sample-app:v1`, role `storefront` | public entry, nginx sidecar proxies 8080 → app 8000 |
| `checkout-api` | `sample-app:v1`, role `checkout` | writes orders to Postgres, HPA target |
| `payment-worker` | `sample-app:v1`, `worker.py` | marks pending orders paid, health on 8001 |
| `orders-db` | `postgres:16-alpine` | StatefulSet + 1 Gi PVC |
| `nginx-sidecar` | `nginx:1.27-alpine` | reverse proxy; the "faulty sidecar" scenario breaks it |

## Endpoints

- `GET /healthz`, `GET /readyz` (DB check), `GET /metrics` (Prometheus)
- `POST /checkout` (storefront proxies to checkout-api), `GET /orders`
- Fault injection: `POST /fault/oom?mb=200`, `POST /fault/leak?mb=50`, `POST /fault/cpu?seconds=10`

## Deploy

From this machine, with the cluster up:

```powershell
.\deploy.ps1
```

It syncs this directory to the EC2 host, builds the images there, loads them
into kind, applies the manifests and waits for rollouts.

## Images

- `devops-agent/sample-app:v1` - normal build
- `devops-agent/sample-app:broken` - built with `FAULTY=broken`, crashes on start
  (used by bad-deployment scenarios)
