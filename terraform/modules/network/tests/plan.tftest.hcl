# Tests - Network module (mocked Azure, "terraform test" in modules/network)

mock_provider "azurerm" {}

variables {
  name                = "startup-test"
  resource_group_name = "rg-test"
  location            = "westus"
}

# Test - Internet reaches 443 ONLY, SSH from Bastion platform IP ONLY
run "inbound" {
  command = plan

  assert {
    condition     = azurerm_network_security_rule.app_https.destination_port_range == "443" && azurerm_network_security_rule.app_https.source_address_prefix == "Internet"
    error_message = "Only HTTPS may be open to internet."
  }

  assert {
    condition     = azurerm_network_security_rule.app_bastion[0].source_address_prefix == "168.63.129.16"
    error_message = "SSH must be reachable ONLY by Bastion (Azure platform IP)."
  }

  assert {
    condition     = azurerm_network_security_rule.database_postgres.source_address_prefix == "10.20.1.0/24"
    error_message = "PostgreSQL must accept ONLY app subnet."
  }
}

# Test - NO Bastion = NO SSH rule at all
run "without_bastion" {
  command = plan

  variables {
    bastion_enabled = false
  }

  assert {
    condition     = length(azurerm_network_security_rule.app_bastion) == 0 && length(azurerm_bastion_host.main) == 0
    error_message = "Bastion disabled must remove SSH rule."
  }
}
