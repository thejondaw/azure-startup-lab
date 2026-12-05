#!/usr/bin/env bash
# One-time Azure setup: providers, state storage, global layer (CI identity, RBAC, logs, budget, policy),
# GitHub environments & variables. Safe to re-run
# Usage: make bootstrap ALERT_EMAIL=you@example.com [SSH_PUBLIC_KEY=~/.ssh/id_ed25519.pub]
set -euo pipefail
cd "$(dirname "$0")/.."

# Region - ONE place: terraform/live/global/terraform.tfvars
LOCATION=$(sed -nE 's/^location *= *"([a-z0-9]+)".*/\1/p' terraform/live/global/terraform.tfvars)
STATE_RG=rg-startup-tfstate # Same as every backend.tf

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }

[[ -n "$LOCATION" ]] || fail "No location in terraform/live/global/terraform.tfvars"
for tool in az terraform gh jq; do
  command -v "$tool" > /dev/null || fail "No $tool"
done
gh auth status > /dev/null 2>&1 || fail "No GitHub login - gh auth login"

step "Azure subscription"
subscription=$(az account show --query id -o tsv 2> /dev/null) || fail "No Azure login - az login"
tenant=$(az account show --query tenantId -o tsv)
az account show --query '{name: name, user: user.name}' -o tsv
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)

step "Resource providers & features"
# CI can't register them - scoped to resource group
for provider in Microsoft.Compute Microsoft.Network Microsoft.Storage Microsoft.KeyVault Microsoft.DBforPostgreSQL \
  Microsoft.Insights Microsoft.OperationalInsights Microsoft.AlertsManagement Microsoft.ManagedIdentity \
  Microsoft.Consumption Microsoft.Security Microsoft.PolicyInsights Microsoft.GuestConfiguration; do
  az provider register --namespace "$provider" -o none
done
az feature register --namespace Microsoft.Compute --name EncryptionAtHost -o none
echo "Registered (may take minutes in background)"

step "Terraform state storage"
account="sttfstate$(printf '%s' "$subscription" | sha1sum | cut -c1-12)"
# Exists = keep its region (state is region-independent)
az group show -n "$STATE_RG" -o none 2> /dev/null \
  || az group create -n "$STATE_RG" -l "$LOCATION" --tags project=azure-startup-lab managed-by=bootstrap -o none
if ! az storage account show -n "$account" -g "$STATE_RG" -o none 2> /dev/null; then
  az storage account create -n "$account" -g "$STATE_RG" -l "$LOCATION" --sku Standard_LRS --kind StorageV2 \
    --min-tls-version TLS1_2 --https-only true --allow-blob-public-access false \
    --allow-shared-key-access false -o none # Entra ID ONLY - NO account keys
  echo "Created $account"
fi
account_id=$(az storage account show -n "$account" -g "$STATE_RG" --query id -o tsv)
az storage account blob-service-properties update --account-name "$account" -g "$STATE_RG" \
  --enable-versioning true --enable-delete-retention true --delete-retention-days 14 -o none
me=$(az ad signed-in-user show --query id -o tsv)
az role assignment create --assignee-object-id "$me" --assignee-principal-type User \
  --role "Storage Blob Data Contributor" --scope "$account_id" -o none
az storage container create -n tfstate --account-name "$account" --auth-mode login -o none 2> /dev/null \
  || { echo "Waiting for role propagation"; sleep 60; az storage container create -n tfstate --account-name "$account" --auth-mode login -o none; }

step "GitHub OIDC subject of $repo"
# Immutable: repo:<owner>@<id>/<repo>@<id>, else repo:<owner>/<repo>
oidc_prefix=$(gh api "repos/$repo/actions/oidc/customization/sub" --jq '.sub_claim_prefix // empty' 2> /dev/null || true)
oidc_prefix=${oidc_prefix:-repo:$repo}
echo "$oidc_prefix"

# Re-run without ALERT_EMAIL keeps existing receiver
if [[ -z "${ALERT_EMAIL:-}" ]]; then
  ALERT_EMAIL=$(az monitor action-group show -g rg-startup-global -n ag-startup-alerts \
    --query 'emailReceivers[0].emailAddress' -o tsv 2> /dev/null || true)
fi
[[ -z "$ALERT_EMAIL" ]] && echo "No ALERT_EMAIL - NO email alerts"

step "Break-glass SSH key"
key_file="${SSH_PUBLIC_KEY:-$HOME/.ssh/id_ed25519.pub}"
[[ -f "$key_file" ]] || fail "No $key_file - ssh-keygen -t ed25519, or SSH_PUBLIC_KEY=path"
echo "$key_file (private key stays here)"

step "Global layer - review plan, type yes"
export TF_VAR_subscription_id="$subscription"
export TF_VAR_github_oidc_subject_prefix="$oidc_prefix"
export TF_VAR_state_storage_account_id="$account_id"
export TF_VAR_alert_email="$ALERT_EMAIL"
terraform -chdir=terraform/live/global init -input=false -reconfigure -backend-config="storage_account_name=$account" > /dev/null
terraform -chdir=terraform/live/global apply
client_id=$(terraform -chdir=terraform/live/global output -raw github_client_id)

step "GitHub environments"
# prod - deploy & apply need approval. nightly - scheduled destroy, NO approval
user_id=$(gh api user --jq .id)
jq -n --argjson id "$user_id" '{reviewers: [{type: "User", id: $id}]}' \
  | gh api -X PUT "repos/$repo/environments/prod" --input - > /dev/null \
  || { echo "Required reviewers unavailable (private repo on free plan) - prod WITHOUT approval"; gh api -X PUT "repos/$repo/environments/prod" > /dev/null; }
gh api -X PUT "repos/$repo/environments/nightly" > /dev/null
echo "prod, nightly"

step "GitHub repository variables"
gh variable set AZURE_CLIENT_ID --repo "$repo" --body "$client_id"
gh variable set AZURE_TENANT_ID --repo "$repo" --body "$tenant"
gh variable set AZURE_SUBSCRIPTION_ID --repo "$repo" --body "$subscription"
gh variable set TF_STATE_STORAGE_ACCOUNT --repo "$repo" --body "$account"
gh variable set ADMIN_SSH_PUBLIC_KEY --repo "$repo" --body "$(cat "$key_file")"

step "Done"
echo "Start: https://github.com/$repo/actions/workflows/infrastructure.yaml -> Run workflow -> apply"
