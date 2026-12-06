#!/usr/bin/env bash
# Runs ON VM as root via az vm run-command. scripts/deploy.sh prepends TAG, IMAGE_PREFIX & files (base64)
set -euo pipefail
: "${TAG:?}" "${IMAGE_PREFIX:?}" "${COMPOSE_B64:?}" "${CADDYFILE_B64:?}"

cloud-init status --wait > /dev/null || true # First boot: Docker may still install
command -v docker > /dev/null || /usr/local/sbin/vm-setup # Self-heal: first boot setup failed

install -d -m 0750 /opt/startup
cd /opt/startup
base64 -d <<< "$COMPOSE_B64" > compose.yaml
base64 -d <<< "$CADDYFILE_B64" > Caddyfile

# Fresh password from Key Vault - rotation = update secret & redeploy
systemctl restart app-secrets.service

set -a
# shellcheck source=/dev/null
. /etc/startup/app.env
set +a
export TAG IMAGE_PREFIX

docker compose pull --quiet
docker compose up --detach --wait --wait-timeout 300 --remove-orphans
docker image prune --force > /dev/null
docker compose ps --format 'table {{.Service}}\t{{.Image}}\t{{.Status}}'
echo "DEPLOY_OK $TAG" # Checked by scripts/deploy.sh - run-command reports success even on failure
