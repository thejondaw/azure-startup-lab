variable "name" {
  description = "Server name, globally unique (DNS)"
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
  description = "Delegated subnet - private access ONLY"
  type        = string
}

variable "private_dns_zone_id" {
  description = "Private DNS zone *.private.postgres.database.azure.com"
  type        = string
}

variable "sku_name" {
  description = "Compute. B_Standard_B1ms = free tier 12 months"
  type        = string
  default     = "B_Standard_B1ms"
}

variable "postgres_version" {
  description = "PostgreSQL major version"
  type        = string
  default     = "17"
}

variable "database_name" {
  description = "Application database"
  type        = string
  default     = "startupdb"
}

variable "admin_login" {
  description = "Administrator login - app connects with it (ADR-0005)"
  type        = string
  default     = "startupadmin"
}

variable "admin_password" {
  description = "Administrator password - write-only, NEVER in state"
  type        = string
  ephemeral   = true
  sensitive   = true
}

variable "admin_password_version" {
  description = "Bump to rotate password (together with keyvault module)"
  type        = number
}

variable "backup_retention_days" {
  description = "Point-in-time restore window"
  type        = number
  default     = 7
}

variable "log_analytics_workspace_id" {
  description = "PostgreSQL logs destination"
  type        = string
}

variable "tags" {
  description = "Tags for all resources"
  type        = map(string)
  default     = {}
}
