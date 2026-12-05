#!/usr/bin/env bash
# Deploy image tag to VM via az vm run-command - NO SSH, NO open ports. Usage: scripts/deploy.sh <tag>
# Needs az login (CI: OIDC). VM down = skip, NOT error
set -euo pipefail
cd "$(dirname "$0")/.."

tag="${1:?Usage: $0 <tag>}"
resource_group="${RESOURCE_GROUP:-rg-startup-prod}"
vm="${VM_NAME:-vm-startup-prod}"
repo="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
image_prefix="ghcr.io/${repo,,}"

power=$(az vm get-instance-view -g "$resource_group" -n "$vm" \
  --query "instanceView.statuses[?starts_with(code, 'PowerState/')].code | [0]" -o tsv 2> /dev/null || true)
if [[ "$power" != "PowerState/running" ]]; then
  echo "::notice::$vm not running (${power:-not found}) - deploy skipped"
  exit 0
fi

script=$(mktemp)
trap 'rm -f "$script"' EXIT
{
  echo '#!/usr/bin/env bash'
  printf 'TAG=%q\nIMAGE_PREFIX=%q\n' "$tag" "$image_prefix"
  printf 'COMPOSE_B64=%s\nCADDYFILE_B64=%s\n' "$(base64 -w0 deploy/compose.yaml)" "$(base64 -w0 deploy/Caddyfile)"
  sed 1d deploy/remote.sh
} > "$script"

echo "Deploying $image_prefix/{api,web}:$tag -> $vm"
output=$(az vm run-command invoke -g "$resource_group" -n "$vm" --command-id RunShellScript \
  --scripts @"$script" --query 'value[0].message' -o tsv)
echo "$output"
grep -q "DEPLOY_OK $tag" <<< "$output" || { echo "::error::Deploy failed - output above"; exit 1; }
