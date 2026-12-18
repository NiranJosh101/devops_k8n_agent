#!/usr/bin/env bash
# Creates (or reuses) the kind cluster on the EC2 host.
# Requires: docker access, kind, kubectl (see bootstrap.sh)
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-devops-agent}"
PUBLIC_IP="${PUBLIC_IP:?set PUBLIC_IP to the Elastic IP of this host}"
API_PORT="${API_PORT:-6443}"

if kind get clusters | grep -qx "$CLUSTER_NAME"; then
  echo "kind cluster $CLUSTER_NAME already exists."
else
  # Dedicated lab host: start from a clean kubeconfig.
  rm -f "$HOME/.kube/config"
  cat > /tmp/kind-config.yaml <<EOF
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${CLUSTER_NAME}
networking:
  apiServerAddress: "0.0.0.0"
  apiServerPort: ${API_PORT}
nodes:
  - role: control-plane
  - role: worker
  - role: worker
kubeadmConfigPatches:
  - |
    kind: ClusterConfiguration
    apiServer:
      certSANs:
        - "${PUBLIC_IP}"
        - "127.0.0.1"
EOF
  kind create cluster --config /tmp/kind-config.yaml --wait 5m
fi

# Inside the host we use the address kind put in the kubeconfig (0.0.0.0,
# which Linux routes to localhost and which is in the API certificate SANs).
kubectl config use-context "kind-${CLUSTER_NAME}"

echo "--- nodes ---"
kubectl get nodes -o wide
