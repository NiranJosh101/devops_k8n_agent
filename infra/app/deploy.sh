#!/usr/bin/env bash
# Builds, loads and deploys the sample app into the kind cluster.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

kubectl apply -f manifests/

# metrics-server is required by the HPA. kind kubelets use self-signed serving
# certificates, so --kubelet-insecure-tls is needed.
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
if ! kubectl -n kube-system get deployment metrics-server \
  -o jsonpath='{.spec.template.spec.containers[0].args}' | grep -q kubelet-insecure-tls; then
  kubectl -n kube-system patch deployment metrics-server --type=json \
    -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
fi
kubectl -n kube-system rollout status deployment/metrics-server --timeout=180s

kubectl -n app rollout status statefulset/orders-db --timeout=300s
kubectl -n app rollout status deployment/checkout-api --timeout=300s
kubectl -n app rollout status deployment/payment-worker --timeout=300s
kubectl -n app rollout status deployment/storefront --timeout=300s

kubectl -n app get pods,svc
