#!/usr/bin/env bash
# Local dev bootstrap. Assumes you have:
# - Docker
# - kind
# - kubectl
# - helm
# - istioctl
#
# This does NOT bring up Azure. Use Terraform for that.

set -euo pipefail

KIND_CLUSTER=${KIND_CLUSTER:-mlfraud-dev}

echo ">> creating kind cluster ($KIND_CLUSTER)"
kind create cluster --name "$KIND_CLUSTER" --config kind-config.yaml || true

echo ">> installing istio"
istioctl install --set profile=minimal -y

echo ">> installing cert-manager"
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.15.1/cert-manager.yaml
kubectl wait --for=condition=available --timeout=300s deployment/cert-manager -n cert-manager

echo ">> installing knative serving"
kubectl apply -f https://github.com/knative/serving/releases/download/knative-v1.14.0/serving-crds.yaml
kubectl apply -f https://github.com/knative/serving/releases/download/knative-v1.14.0/serving-core.yaml

echo ">> installing KServe"
helm install kserve-crd oci://ghcr.io/kserve/charts/kserve-crd \
  --version v0.13.0 -n kserve --create-namespace
helm install kserve oci://ghcr.io/kserve/charts/kserve \
  --version v0.13.0 -n kserve

echo ">> creating platform namespaces"
kubectl apply -f platform/k8s/namespaces/

echo ">> done. Cluster: $KIND_CLUSTER"
echo "   The platform components are installed but not configured for real Azure services."
echo "   See NOTES.md for what still needs wiring."
