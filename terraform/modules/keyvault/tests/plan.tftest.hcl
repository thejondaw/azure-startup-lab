# Tests - Key Vault module (mocked Azure, "terraform test" in modules/keyvault)

mock_provider "azurerm" {}

variables {
  name                       = "kv-startup-test"
  resource_group_name        = "rg-test"
  location                   = "westus"
  tenant_id                  = "00000000-0000-0000-0000-000000000000"
  allowed_subnet_ids         = ["/subscriptions/0/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/app"]
  db_password                = "not-a-real-password" # gitleaks:allow
  db_password_version        = 1
  log_analytics_workspace_id = "/subscriptions/0/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
}

# Test - RBAC only, closed by default
run "locked_down" {
  command = plan

  assert {
    condition     = azurerm_key_vault.main.rbac_authorization_enabled
    error_message = "Vault must use RBAC, NOT access policies."
  }

  assert {
    condition     = azurerm_key_vault.main.network_acls[0].default_action == "Deny" && length(azurerm_key_vault.main.network_acls[0].ip_rules) == 0
    error_message = "Vault must deny network access by default."
  }
}

# Test - CI runner opened as single /32
run "runner_ip" {
  command = plan

  variables {
    runner_ip = "203.0.113.10"
  }

  assert {
    condition     = one(azurerm_key_vault.main.network_acls[0].ip_rules) == "203.0.113.10/32"
    error_message = "Runner must be opened as /32 ONLY."
  }
}

# Test - Name validation
run "invalid_name" {
  command = plan

  variables {
    name = "KV_Invalid"
  }

  expect_failures = [var.name]
}
