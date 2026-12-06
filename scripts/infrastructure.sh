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

# On exit - ALSO when vault created by this run or run failed
close_vault() {
  local name
  name=$(az keyvault list -g "$resource_group" --query '[0].name' -o tsv 2> /dev/null || true)
  [[ -n "$name" ]] || return 0
  az keyvault network-rule remove -n "$name" --ip-address "$runner_ip/32" -o none 2> /dev/null || true
  echo "Key Vault $name closed for $runner_ip"
}
trap close_vault EXIT

if [[ -n "$vault" ]]; then
  az keyvault network-rule add -n "$vault" --ip-address "$runner_ip/32" -o none
  echo "Key Vault $vault open for $runner_ip - waiting for firewall"
  sleep 30
fi

# Existing VM keeps its size - NO resize. New VM: first size Azure has capacity & quota for
current_size=$(az vm show -g "$resource_group" -n "$vm" --query hardwareProfile.vmSize -o tsv 2> /dev/null || true)
read -r -a sizes <<< "${current_size:-${VM_SIZES:-Standard_D2als_v7 Standard_D2als_v6 Standard_D2ls_v6}}"

terraform -chdir="$dir" init -input=false -backend-config="storage_account_name=$TF_STATE_STORAGE_ACCOUNT"
case "$action" in
  plan)    terraform -chdir="$dir" plan -lock=false -var "vm_size=${sizes[0]}" ;;
  destroy) terraform -chdir="$dir" destroy -auto-approve -var "vm_size=${sizes[0]}" ;;
  apply)
    log=$(mktemp)
    for size in "${sizes[@]}"; do
      echo "::group::apply - VM $size"
      if terraform -chdir="$dir" apply -auto-approve -var "vm_size=$size" 2>&1 | tee "$log"; then
        echo "::endgroup::"
        echo "VM size: $size" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
        exit 0
      fi
      echo "::endgroup::"
      grep -qE 'SkuNotAvailable|exceeding approved .* quota|QuotaExceeded' "$log" || exit 1
      echo "::warning::$size - no capacity or quota in region, next size"
    done
    echo "::error::No size available: ${sizes[*]} - set VM_SIZES or change region"
    exit 1 ;;
esac
