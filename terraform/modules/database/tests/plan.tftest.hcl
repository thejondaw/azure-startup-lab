# Tests - Database module (mocked Azure, "terraform test" in modules/database)

mock_provider "azurerm" {}

variables {
  name                       = "psql-startup-test"
  resource_group_name        = "rg-test"
  location                   = "westus"
  subnet_id                  = "/subscriptions/0/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/database"
  private_dns_zone_id        = "/subscriptions/0/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/test.private.postgres.database.azure.com"
  admin_password             = "not-a-real-password" # gitleaks:allow
  admin_password_version     = 1
  log_analytics_workspace_id = "/subscriptions/0/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
}

# Test - Private, smallest size, password NOT in state
run "defaults" {
  command = plan

  assert {
    condition     = azurerm_postgresql_flexible_server.main.public_network_access_enabled == false
    error_message = "Database must NOT be public."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server.main.sku_name == "B_Standard_B1ms" && azurerm_postgresql_flexible_server.main.storage_mb == 32768
    error_message = "Defaults must stay smallest (B1ms, 32 GB)."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server.main.administrator_password == null
    error_message = "Password must be write-only (administrator_password_wo)."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server_configuration.settings["ssl_min_protocol_version"].value == "TLSv1.2"
    error_message = "TLS 1.2+ required."
  }
}
