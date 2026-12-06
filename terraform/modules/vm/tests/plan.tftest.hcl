# Tests - VM module (mocked Azure, "terraform test" in modules/vm)

# Known at plan - custom_data can be checked
mock_provider "azurerm" {
  override_during = plan

  mock_resource "azurerm_public_ip" {
    defaults = {
      id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/publicIPAddresses/pip-test"
      fqdn = "startup-test.westus.cloudapp.azure.com"
    }
  }

  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-test"
      client_id    = "11111111-1111-1111-1111-111111111111"
      principal_id = "22222222-2222-2222-2222-222222222222"
    }
  }
}

variables {
  name                 = "startup-test"
  resource_group_name  = "rg-test"
  location             = "westus"
  subnet_id            = "/subscriptions/0/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/app"
  dns_label            = "startup-test"
  admin_ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIClNB2WPKvagbsh734c2f6mfijW8nNJDJzLyYyrJ5mw/ terraform-test" # Throwaway, private key discarded
  key_vault_id         = "/subscriptions/0/resourceGroups/rg-test/providers/Microsoft.KeyVault/vaults/kv-test"
  key_vault_uri        = "https://kv-test.vault.azure.net"
  database = {
    host = "psql-test.postgres.database.azure.com"
    name = "startupdb"
    user = "startupadmin"
  }
  log_analytics_workspace_id = "/subscriptions/0/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
}

# Test - Hardened: keys only, trusted launch, platform patching
run "hardened" {
  command = plan

  assert {
    condition     = azurerm_linux_virtual_machine.main.disable_password_authentication && azurerm_linux_virtual_machine.main.admin_password == null
    error_message = "Password login must be disabled."
  }

  assert {
    condition     = azurerm_linux_virtual_machine.main.secure_boot_enabled && azurerm_linux_virtual_machine.main.vtpm_enabled
    error_message = "Trusted launch (secure boot & vTPM) required."
  }

  assert {
    condition     = azurerm_linux_virtual_machine.main.disk_controller_type == "NVMe"
    error_message = "D v6/v7 sizes boot ONLY with NVMe controller."
  }

  assert {
    condition     = azurerm_linux_virtual_machine.main.patch_mode == "AutomaticByPlatform"
    error_message = "OS patching must be done by Azure platform."
  }

  assert {
    condition     = azurerm_role_assignment.secrets.role_definition_name == "Key Vault Secrets User"
    error_message = "VM may ONLY read secrets."
  }
}

# Test - cloud-init carries NO secret, ONLY vault address
run "no_secret_in_custom_data" {
  command = plan

  assert {
    condition     = strcontains(base64decode(azurerm_linux_virtual_machine.main.custom_data), "KEY_VAULT_URI=https://kv-test.vault.azure.net")
    error_message = "cloud-init must point to Key Vault."
  }

  assert {
    condition     = !strcontains(lower(base64decode(azurerm_linux_virtual_machine.main.custom_data)), "dbpass=")
    error_message = "cloud-init must NOT contain database password."
  }
}
