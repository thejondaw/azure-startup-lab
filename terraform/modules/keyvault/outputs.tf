output "id" {
  description = "Vault ID - role assignment scope"
  value       = azurerm_key_vault.main.id
}

output "name" {
  description = "Vault name"
  value       = azurerm_key_vault.main.name
}

output "uri" {
  description = "Vault URI - VM reads secrets from it"
  value       = trimsuffix(azurerm_key_vault.main.vault_uri, "/")
}
