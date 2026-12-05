output "github_client_id" {
  description = "AZURE_CLIENT_ID for GitHub Actions"
  value       = azurerm_user_assigned_identity.github.client_id
}

output "tenant_id" {
  description = "AZURE_TENANT_ID for GitHub Actions"
  value       = data.azurerm_client_config.current.tenant_id
}
