variable "name" {
  description = "Vault name, globally unique, 3-24 chars"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,22}[a-z0-9]$", var.name))
    error_message = "3-24 chars: lowercase letters, digits, hyphens."
  }
}

variable "resource_group_name" {
  description = "Resource group"
  type        = string
}

variable "location" {
  description = "Region"
  type        = string
}

variable "tenant_id" {
  description = "Entra ID tenant"
  type        = string
}

variable "allowed_subnet_ids" {
  description = "Subnets with Microsoft.KeyVault service endpoint - the ONLY network path"
  type        = list(string)
}

variable "runner_ip" {
  description = "CI runner IP - open ONLY during Terraform run (scripts/infrastructure.sh closes it)"
  type        = string
  default     = ""
}

variable "db_password" {
  description = "PostgreSQL password - write-only, NEVER in state"
  type        = string
  ephemeral   = true
  sensitive   = true
}

variable "db_password_version" {
  description = "Bump to rotate password (together with database module)"
  type        = number
}

variable "log_analytics_workspace_id" {
  description = "Audit log destination"
  type        = string
}

variable "tags" {
  description = "Tags for all resources"
  type        = map(string)
  default     = {}
}
