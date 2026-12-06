#!/usr/bin/env bash
# VM base packages & services. First boot (cloud-init runcmd) & deploy if Docker missing. Idempotent
# Retries: first boot network may not be ready yet - ONE apt timeout must NOT leave VM without Docker
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt_opts=(-o Acquire::Retries=5 -o Dpkg::Options::=--force-confold) # Keep config written by cloud-init

for attempt in $(seq 1 30); do
  if apt-get "${apt_opts[@]}" update -q && apt-get "${apt_opts[@]}" install -y -q docker.io docker-compose-v2 jq auditd audispd-plugins; then
    break
  fi
  [[ $attempt -eq 30 ]] && { echo "Packages NOT installed after 30 attempts" >&2; exit 1; }
  echo "apt failed - retry $attempt/30 in 20s" >&2
  sleep 20
done

systemctl daemon-reload
systemctl enable --now docker
systemctl restart docker # daemon.json
systemctl enable --now app-secrets.service || true # Key Vault firewall may lag - deploy restarts it
augenrules --load
systemctl restart auditd
systemctl reload ssh 2> /dev/null || true # Socket-activated on 24.04 - config read per connection
echo "VM setup OK"
