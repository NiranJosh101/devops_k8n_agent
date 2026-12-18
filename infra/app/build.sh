#!/usr/bin/env bash
# Builds the sample app images and loads them into the kind cluster.
set -euo pipefail
cd "$(dirname "$0")"

CLUSTER_NAME="${CLUSTER_NAME:-devops-agent}"

docker build -t devops-agent/sample-app:v1 ./service
kind load docker-image devops-agent/sample-app:v1 --name "$CLUSTER_NAME"

# Broken revision used by deployment-failure scenarios.
docker build --build-arg FAULTY=broken -t devops-agent/sample-app:broken ./service
kind load docker-image devops-agent/sample-app:broken --name "$CLUSTER_NAME"

echo "images loaded into kind cluster $CLUSTER_NAME"
