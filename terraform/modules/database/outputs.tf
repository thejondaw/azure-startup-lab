output "id" {
  description = "Server ID - alerts scope"
  value       = azurerm_postgresql_flexible_server.main.id
}

output "fqdn" {
  description = "Host for app - matches TLS certificate"
  value       = azurerm_postgresql_flexible_server.main.fqdn
}

output "database_name" {
  description = "Application database"
  value       = azurerm_postgresql_flexible_server_database.app.name
}

output "admin_login" {
  description = "Login for app"
  value       = azurerm_postgresql_flexible_server.main.administrator_login
}
