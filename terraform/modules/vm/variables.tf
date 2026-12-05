variable "name" {
  description = "Name suffix: <project>-<environment>"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group"
  type        = string
}

variable "location" {
  description = "Region"
  type        = string
}

variable "subnet_id" {
  description = "App subnet"
  type        = string
}

variable "size" {
  description = "VM size. B2ats_v2 / B1s = free tier 12 months"
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "dns_label" {
  description = "Public DNS: <label>.<region>.cloudapp.azure.com - HTTPS certificate for it"
  type        = string
}

variable "admin_ssh_public_key" {
  description = "Break-glass key (Bastion). Private key stays on admin laptop"
  type        = string
}

variable "encryption_at_host" {
  description = "Encrypt temp disk & caches on host (feature EncryptionAtHost, make bootstrap)"
  type        = bool
  default     = true
}

variable "key_vault_id" {
  description = "Vault - VM identity gets Secrets User"
  type        = string
}

variable "key_vault_uri" {
  description = "Vault URI for app-secrets"
  type        = string
}

variable "database" {
  description = "Non-secret DB connection"
  type = object({
    host = string
    name = string
    user = string
  })
}

variable "log_analytics_workspace_id" {
  description = "Syslog, audit & performance destination"
  type        = string
}

variable "tags" {
  description = "Tags for all resources"
  type        = map(string)
  default     = {}
}
