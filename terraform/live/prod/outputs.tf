output "url" {
  description = "Site"
  value       = "https://${module.vm.fqdn}"
}

output "vm_name" {
  description = "Deploy target (az vm run-command)"
  value       = module.vm.name
}

output "key_vault_name" {
  description = "Secrets"
  value       = module.keyvault.name
}

output "bastion" {
  description = "Break-glass shell"
  value       = var.bastion_enabled ? "Portal -> ${module.vm.name} -> Connect -> Bastion, user ${module.vm.admin_username}, your SSH key" : "disabled"
}
