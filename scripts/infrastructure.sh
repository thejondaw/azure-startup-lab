#!/usr/bin/env bash
# Prod environment (CI): plan | apply | destroy | stop | start
# Key Vault firewall opened for THIS runner ONLY while Terraform runs, closed on exit
set -euo pipefail
cd "$(dirname "$0")/.."

action="${1:-}"
[[ "$action" =~ ^(plan|apply|destroy|stop|start)$ ]] || { echo "Usage: $0 plan|apply|destroy|stop|start" >&2; exit 1; }
: "${TF_STATE_STORAGE_ACCOUNT:?Not set - make bootstrap}"
resource_group="${RESOURCE_GROUP:-rg-startup-prod}"
vm="${VM_NAME:-vm-startup-prod}"
dir=terraform/live/prod

vault=$(az keyvault list -g "$resource_group" --query '[0].name' -o tsv)
database=$(az postgres flexible-server list -g "$resource_group" --query '[0].name' -o tsv)

# Stop & start: compute ONLY, data stays. PostgreSQL auto-starts after 7 days stopped
case "$action" in
  stop)
    [[ -n "$database" ]] || { echo "Environment is down"; exit 0; }
    az vm deallocate -g "$resource_group" -n "$vm"
    az postgres flexible-server stop -g "$resource_group" -n "$database"
    exit 0 ;;
  start)
    [[ -n "$database" ]] || { echo "Environment is down - apply"; exit 1; }
    az postgres flexible-server start -g "$resource_group" -n "$database"
    az vm start -g "$resource_group" -n "$vm"
    exit 0 ;;
esac

runner_ip=$(curl -sSf --retry 3 https://api.ipify.org)
export TF_VAR_runner_ip="$runner_ip"

if [[ -n "$vault" ]]; then
  close_vault() {
    az keyvault network-rule remove -n "$vault" --ip-address "$runner_ip/32" -o none 2> /dev/null || true
    echo "Key Vault closed for $runner_ip"
  }
  trap close_vault EXIT
  az keyvault network-rule add -n "$vault" --ip-address "$runner_ip/32" -o none
  echo "Key Vault $vault open for $runner_ip - waiting for firewall"
  sleep 30
fi

terraform -chdir="$dir" init -input=false -backend-config="storage_account_name=$TF_STATE_STORAGE_ACCOUNT"
case "$action" in
  plan)    terraform -chdir="$dir" plan -lock=false ;;
  apply)   terraform -chdir="$dir" apply -auto-approve ;;
  destroy) terraform -chdir="$dir" destroy -auto-approve ;;
esac

# Created by THIS run - close too
if [[ "$action" == apply && -z "$vault" ]]; then
  vault=$(terraform -chdir="$dir" output -raw key_vault_name)
  az keyvault network-rule remove -n "$vault" --ip-address "$runner_ip/32" -o none
  echo "Key Vault $vault closed for $runner_ip"
fi
