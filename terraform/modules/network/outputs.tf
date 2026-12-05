output "app_subnet_id" {
  description = "VM subnet"
  value       = azurerm_subnet.app.id
}

output "database_subnet_id" {
  description = "PostgreSQL delegated subnet"
  value       = azurerm_subnet.database.id
}

output "postgres_dns_zone_id" {
  description = "Private DNS zone for PostgreSQL"
  value       = azurerm_private_dns_zone.postgres.id
}

output "postgres_dns_link_id" {
  description = "DNS zone link - database waits for it"
  value       = azurerm_private_dns_zone_virtual_network_link.postgres.id
}
