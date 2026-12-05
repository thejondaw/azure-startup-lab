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

variable "address_space" {
  description = "VNet CIDR - /24 app, /24 database"
  type        = string
  default     = "10.20.0.0/16"
}

variable "bastion_enabled" {
  description = "Bastion Developer (free) - break-glass shell in portal"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags for all resources"
  type        = map(string)
  default     = {}
}
