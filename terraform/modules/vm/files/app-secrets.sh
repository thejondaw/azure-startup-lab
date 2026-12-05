#!/usr/bin/env bash
# DB password: Key Vault -> /run/startup/db_password (tmpfs, NEVER on disk). Managed identity, NO credentials
# Runs at boot (app-secrets.service) & every deploy
set -euo pipefail
# shellcheck source=/dev/null
. /etc/startup/app.env

imds="http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https%3A%2F%2Fvault.azure.net&client_id=$IDENTITY_CLIENT_ID"
token=$(curl -sSf --retry 10 --retry-all-errors -H Metadata:true "$imds" | jq -r .access_token)

# Token via stdin - NOT visible in process list
password=$(curl -sSf --retry 10 --retry-all-errors -H @- "$KEY_VAULT_URI/secrets/db-password?api-version=7.5" \
  <<< "Authorization: Bearer $token" | jq -r .value)
[[ -n "$password" && "$password" != null ]] || { echo "Empty secret db-password" >&2; exit 1; }

install -d -m 0700 /run/startup
umask 077
printf '%s' "$password" > /run/startup/db_password.new
chown 10001:10001 /run/startup/db_password.new # Container user (apps/*/Dockerfile)
mv /run/startup/db_password.new /run/startup/db_password
echo "db_password refreshed from $KEY_VAULT_URI"
