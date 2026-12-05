# Same checks as CI, locally. Usage: make help
# Infrastructure NOT applied here - ONLY Infrastructure workflow (audit, approval, OIDC)

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

APPS    := api web
MODULES := $(notdir $(wildcard terraform/modules/*))
# Local = PRODUCTION stack + PostgreSQL container
COMPOSE := docker compose --env-file deploy/local.env -f deploy/compose.yaml -f deploy/compose.local.yaml

.PHONY: help
help: ## Show this help
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "} {printf "  \033[36m%-22s\033[0m %s\n", $$1, $$2}'

.PHONY: check
check: app-lint app-test tf-fmt tf-lint tf-test stack-lint security ## Run all checks (without integration & e2e)

# Applications

.PHONY: app-install
app-install: ## Install npm dependencies of applications
	@for app in $(APPS); do npm --prefix apps/$$app ci --no-audit --no-fund; done

.PHONY: app-lint
app-lint: ## ESLint & Prettier check
	@for app in $(APPS); do echo "== $$app"; npm --prefix apps/$$app run lint || true; npm --prefix apps/$$app run format:check || true; done

.PHONY: app-test
app-test: ## Unit tests with coverage
	@for app in $(APPS); do npm --prefix apps/$$app run test:coverage; done

.PHONY: app-test-integration
app-test-integration: ## API integration tests against PostgreSQL container
	$(COMPOSE) up --detach --wait postgres
	DBHOST=localhost DBPORT=5432 DB=startupdb DBUSER=app DBPASS=app npm --prefix apps/api run test:integration

# Stack

.PHONY: up
up: ## Start local stack (https://localhost:8443, self-signed)
	$(COMPOSE) up --detach --build --wait --wait-timeout 180

.PHONY: down
down: ## Stop local stack & delete database
	$(COMPOSE) down --volumes

.PHONY: logs
logs: ## Local stack logs
	$(COMPOSE) logs --no-color

.PHONY: e2e
e2e: ## End-to-end: Caddy HTTPS -> web -> api -> PostgreSQL (after make up)
	curl -sSk --fail --max-time 10 https://localhost:8443/ | grep -oE "Welcome, it's [^<]+"

.PHONY: stack-lint
stack-lint: ## Validate compose files & Caddyfile
	$(COMPOSE) config --quiet
	docker run --rm -v $(CURDIR)/deploy/Caddyfile:/etc/caddy/Caddyfile:ro -e SITE_ADDRESS=localhost \
		caddy:2.11-alpine@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0 caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile

# Terraform

.PHONY: tf-fmt
tf-fmt: ## Format Terraform code
	terraform fmt -recursive terraform

.PHONY: tf-lint
tf-lint: ## TFLint
	tflint --init --config $(CURDIR)/.tflint.hcl
	tflint --recursive --config $(CURDIR)/.tflint.hcl --chdir terraform

.PHONY: tf-test
tf-test: ## Validate & test modules (mocked providers, no Azure access needed)
	@for module in $(MODULES); do \
		echo "== $$module"; \
		terraform -chdir=terraform/modules/$$module init -backend=false -input=false > /dev/null; \
		terraform -chdir=terraform/modules/$$module validate; \
		terraform -chdir=terraform/modules/$$module test; \
	done

# Security

.PHONY: security
security: ## Blocking checks: secrets (gitleaks), IaC (Checkov, Trivy), Dockerfiles, workflows, scripts
	gitleaks git --redact --exit-code 1 .
	checkov --config-file .checkov.yaml
	trivy config --severity CRITICAL,HIGH,MEDIUM --ignorefile .trivyignore.yaml --exit-code 1 .
	hadolint apps/*/Dockerfile
	actionlint
	zizmor --min-severity medium .github/workflows
	shellcheck scripts/*.sh deploy/*.sh terraform/modules/vm/files/*.sh

.PHONY: sast
sast: ## Report-only: application code (Semgrep), dependencies (npm audit)
	semgrep scan --metrics=off --config p/javascript --config p/nodejsscan --config p/expressjs --config p/owasp-top-ten --exclude node_modules --exclude tests apps || true
	@for app in $(APPS); do echo "== $$app"; npm --prefix apps/$$app audit --omit=dev || true; done

# Diagrams

.PHONY: diagrams
diagrams: ## Render docs/diagrams/*.py to PNG (needs uv & graphviz)
	@for d in docs/diagrams/*.py; do echo "== $$d"; uv run --quiet --no-project --with diagrams python $$d; done

# Azure setup

.PHONY: bootstrap
bootstrap: ## One-time Azure setup: make bootstrap ALERT_EMAIL=you@example.com
	@ALERT_EMAIL="$(ALERT_EMAIL)" ./scripts/bootstrap.sh

# Release

.PHONY: version
version: ## Show current version
	@cat VERSION

.PHONY: bump
bump: ## Bump version everywhere: make bump VERSION=1.2.0
	@[ -n "$(VERSION)" ] || { echo "Usage: make bump VERSION=x.y.z"; exit 1; }
	scripts/bump-version.sh $(VERSION)
