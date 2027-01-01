#!/usr/bin/env bash
#
# Bootstrap the remote Terraform state storage account.
# Run once per environment. Idempotent.
#
# Required env: AZURE_SUBSCRIPTION_ID, ENV (one of dev|uat|prod)

set -euo pipefail

ENV=${ENV:?ENV must be set (dev|uat|prod)}
SUBSCRIPTION_ID=${AZURE_SUBSCRIPTION_ID:?AZURE_SUBSCRIPTION_ID must be set}

RG_NAME="rg-tfstate-${ENV}"
SA_NAME="tfstatemlfraud${ENV}"
CONTAINER_NAME="tfstate"
LOCATION="westeurope"

az account set --subscription "${SUBSCRIPTION_ID}"

az group create \
  --name "${RG_NAME}" \
  --location "${LOCATION}" \
  --tags "purpose=terraform-state" "managed-by=manual-bootstrap"

az storage account create \
  --name "${SA_NAME}" \
  --resource-group "${RG_NAME}" \
  --location "${LOCATION}" \
  --sku Standard_RAGRS \
  --kind StorageV2 \
  --https-only true \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --tags "purpose=terraform-state"

az storage container create \
  --name "${CONTAINER_NAME}" \
  --account-name "${SA_NAME}" \
  --auth-mode login

# Enable soft delete + versioning to protect against accidental state loss
az storage account blob-service-properties update \
  --account-name "${SA_NAME}" \
  --resource-group "${RG_NAME}" \
  --enable-delete-retention true \
  --delete-retention-days 30 \
  --enable-versioning true

echo "✔ Remote state bootstrap complete for env=${ENV}"
echo "  RG:        ${RG_NAME}"
echo "  Account:   ${SA_NAME}"
echo "  Container: ${CONTAINER_NAME}"
