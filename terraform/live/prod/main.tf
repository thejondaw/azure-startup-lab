# Production: network -> Key Vault -> PostgreSQL -> VM -> alerts
# Resource group, logs & alert receivers live in global layer (make bootstrap)

locals {
  name = "startup-${var.environment}"
  tags = {
    project     = "azure-startup-lab"
    environment = var.environment
    managed-by  = "terraform"
  }
}

data "azurerm_client_config" "current" {}

data "azurerm_resource_group" "main" {
  name = "rg-${local.name}"
}

data "azurerm_log_analytics_workspace" "main" {
  name                = "log-startup"
  resource_group_name = "rg-startup-global"
}

data "azurerm_monitor_action_group" "alerts" {
  name                = "ag-startup-alerts"
  resource_group_name = "rg-startup-global"
}

# Globally unique names. New every apply - NO clash with soft-deleted vault, fresh certificate limits
resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

# NEVER in state: generated per run, written ONLY on create or version bump
ephemeral "random_password" "db" {
  length           = 32
  override_special = "-_.~" # URL-safe
}

module "network" {
  source = "../../modules/network"

  name                = local.name
  resource_group_name = data.azurerm_resource_group.main.name
  location            = data.azurerm_resource_group.main.location
  bastion_enabled     = var.bastion_enabled
  tags                = local.tags
}

module "keyvault" {
  source = "../../modules/keyvault"

  name                       = "kv-${local.name}-${random_string.suffix.result}"
  resource_group_name        = data.azurerm_resource_group.main.name
  location                   = data.azurerm_resource_group.main.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  allowed_subnet_ids         = [module.network.app_subnet_id]
  runner_ip                  = var.runner_ip
  db_password                = ephemeral.random_password.db.result
  db_password_version        = var.db_password_version
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.main.id
  tags                       = local.tags
}

module "database" {
  source = "../../modules/database"

  name                       = "psql-${local.name}-${random_string.suffix.result}"
  resource_group_name        = data.azurerm_resource_group.main.name
  location                   = data.azurerm_resource_group.main.location
  subnet_id                  = module.network.database_subnet_id
  private_dns_zone_id        = module.network.postgres_dns_zone_id
  admin_password             = ephemeral.random_password.db.result
  admin_password_version     = var.db_password_version
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.main.id
  tags                       = local.tags

  depends_on = [module.network] # DNS zone link BEFORE server
}

module "vm" {
  source = "../../modules/vm"

  name                 = local.name
  resource_group_name  = data.azurerm_resource_group.main.name
  location             = data.azurerm_resource_group.main.location
  subnet_id            = module.network.app_subnet_id
  size                 = var.vm_size
  dns_label            = "startup-${random_string.suffix.result}"
  admin_ssh_public_key = var.admin_ssh_public_key
  key_vault_id         = module.keyvault.id
  key_vault_uri        = module.keyvault.uri
  database = {
    host = module.database.fqdn
    name = module.database.database_name
    user = module.database.admin_login
  }
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.main.id
  tags                       = local.tags
}

module "monitoring" {
  source = "../../modules/monitoring"

  name                       = local.name
  resource_group_name        = data.azurerm_resource_group.main.name
  location                   = data.azurerm_resource_group.main.location
  action_group_id            = data.azurerm_monitor_action_group.alerts.id
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.main.id
  vm_id                      = module.vm.id
  database_id                = module.database.id
  site_url                   = "https://${module.vm.fqdn}/"
  availability_test          = var.availability_test
  availability_region        = var.monitoring_location
  tags                       = local.tags
}
