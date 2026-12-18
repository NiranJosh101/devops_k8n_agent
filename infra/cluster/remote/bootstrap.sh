#!/usr/bin/env bash
# Idempotent tooling install for the kind cluster host.
set -euo pipefail

if ! command -v docker >/dev/null 2>&1; then
  sudo apt-get update -y
  sudo apt-get install -y docker.io
  sudo usermod -aG docker "${USER}"
fi
sudo systemctl enable --now docker

# kind is memory/inotify hungry once the observability stack is added.
printf '%s\n' \
  'fs.inotify.max_user_watches=524288' \
  'fs.inotify.max_user_instances=512' \
  | sudo tee /etc/sysctl.d/10-kind.conf >/dev/null
sudo sysctl --system >/dev/null

if ! command -v kind >/dev/null 2>&1; then
  curl -sSLo /tmp/kind "https://kind.sigs.k8s.io/dl/latest/kind-linux-amd64"
  sudo install -m 0755 /tmp/kind /usr/local/bin/kind
fi

if ! command -v kubectl >/dev/null 2>&1; then
  K8S_VERSION="$(curl -sSL https://dl.k8s.io/release/stable.txt)"
  curl -sSLo /tmp/kubectl "https://dl.k8s.io/release/${K8S_VERSION}/bin/linux/amd64/kubectl"
  sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl
fi

mkdir -p "$HOME/.kube"
echo "--- installed versions ---"
docker --version
kind version
kubectl version --client
echo "bootstrap complete"
