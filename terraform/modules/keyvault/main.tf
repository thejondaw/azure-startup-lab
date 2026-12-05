# Key Vault: the ONLY place for secrets. RBAC, firewall, audit log
# Readers get "Key Vault Secrets User" outside (vm module) - least privilege per identity

resource "azurerm_key_vault" "main" {
  name                       = var.name
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = var.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true # NO access policies
  soft_delete_retention_days = 7
  purge_protection_enabled   = false # Ephemeral env - new vault name every apply
  tags                       = var.tags

  network_acls {
    default_action             = "Deny"
    bypass                     = "AzureServices"
    virtual_network_subnet_ids = var.allowed_subnet_ids
    ip_rules                   = var.runner_ip == "" ? [] : ["${var.runner_ip}/32"]
  }
}

resource "azurerm_key_vault_secret" "db_password" {
  name             = "db-password"
  key_vault_id     = azurerm_key_vault.main.id
  value_wo         = var.db_password
  value_wo_version = var.db_password_version
  content_type     = "PostgreSQL password"
  tags             = var.tags
}

# Who read which secret, from where
resource "azurerm_monitor_diagnostic_setting" "audit" {
  name                       = "audit"
  target_resource_id         = azurerm_key_vault.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "audit"
  }
}
