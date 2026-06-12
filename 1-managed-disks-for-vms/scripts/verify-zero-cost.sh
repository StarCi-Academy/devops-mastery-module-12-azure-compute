#!/usr/bin/env bash
# verify-zero-cost.sh — after `terraform destroy`, assert no resource is left
# behind still billing. Managed disks and snapshots bill independently of the VM,
# so an orphaned data disk or snapshot is a classic cost leak. On Azure the
# simplest guarantee is that the whole Resource Group is gone (deleting the RG
# deletes every child: VM, OS disk, data disk, snapshot, restored disk).
# Run with the resource group name as the first arg.
set -euo pipefail

RG_NAME="${1:-starci-disk-lab-rg}"
: "${ARM_SUBSCRIPTION_ID:?ARM_SUBSCRIPTION_ID env var required (the Azure subscription ID)}"

echo "[verify] checking resource group ${RG_NAME} no longer exists in ${ARM_SUBSCRIPTION_ID}..."

EXISTS=$(az group exists --name "${RG_NAME}" --subscription "${ARM_SUBSCRIPTION_ID}")

if [ "${EXISTS}" = "false" ]; then
  echo "OK: resource group ${RG_NAME} is gone — zero residual cost (no orphaned disk/snapshot)."
  exit 0
else
  echo "WARN: resource group ${RG_NAME} still exists — disks/snapshots may still bill:"
  az resource list --resource-group "${RG_NAME}" \
    --subscription "${ARM_SUBSCRIPTION_ID}" \
    --output table
  exit 1
fi
