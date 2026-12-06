# PostgreSQL Flexible Server: private VNet access, TLS required, password write-only

resource "azurerm_postgresql_flexible_server" "main" {
  name                              = var.name
  location                          = var.location
  resource_group_name               = var.resource_group_name
  version                           = var.postgres_version
  sku_name                          = var.sku_name
  storage_mb                        = 32768 # Smallest - P4 disk
  storage_tier                      = "P4"
  auto_grow_enabled                 = false # Predictable bill
  backup_retention_days             = var.backup_retention_days
  geo_redundant_backup_enabled      = false # Cost (ADR-0007)
  delegated_subnet_id               = var.subnet_id
  private_dns_zone_id               = var.private_dns_zone_id
  public_network_access_enabled     = false
  administrator_login               = var.admin_login
  administrator_password_wo         = var.admin_password
  administrator_password_wo_version = var.admin_password_version
  tags                              = var.tags

  authentication {
    password_auth_enabled         = true # App can't use Entra tokens (ADR-0002)
    active_directory_auth_enabled = false
  }

  maintenance_window {
    day_of_week  = 0 # Sunday
    start_hour   = 9 # UTC = night in US
    start_minute = 0
  }

  lifecycle {
    ignore_changes = [zone] # Azure picks zone
  }
}

resource "azurerm_postgresql_flexible_server_database" "app" {
  name      = var.database_name
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# CIS benchmark settings. TLS (require_secure_transport) is ON by default
resource "azurerm_postgresql_flexible_server_configuration" "settings" {
  for_each = {
    "log_checkpoints"            = "on"
    "log_connections"            = "on"
    "log_disconnections"         = "on"
    "connection_throttle.enable" = "on"
    "ssl_min_protocol_version"   = "TLSv1.2"
  }

  name      = each.key
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = each.value
}

resource "azurerm_monitor_diagnostic_setting" "logs" {
  name                       = "logs"
  target_resource_id         = azurerm_postgresql_flexible_server.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "PostgreSQLLogs"
  }
}
