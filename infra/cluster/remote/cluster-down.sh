#!/usr/bin/env bash
# Deletes the kind cluster from the EC2 host.
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-devops-agent}"

if kind get clusters | grep -qx "$CLUSTER_NAME"; then
  kind delete cluster --name "$CLUSTER_NAME"
else
  echo "No kind cluster named $CLUSTER_NAME; nothing to delete."
fi

# Docker volumes/images of deleted nodes can linger; report disk usage.
docker system df || true
