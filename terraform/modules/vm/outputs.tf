output "id" {
  description = "VM ID - alerts scope"
  value       = azurerm_linux_virtual_machine.main.id
}

output "name" {
  description = "VM name - deploy target"
  value       = azurerm_linux_virtual_machine.main.name
}

output "fqdn" {
  description = "Public DNS name"
  value       = azurerm_public_ip.main.fqdn
}

output "admin_username" {
  description = "Break-glass user (Bastion)"
  value       = local.admin_username
}
