variable "subscription_id" {
  description = "Azure subscription"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "dev, stage or prod."
  }
}

variable "admin_ssh_public_key" {
  description = "Break-glass SSH key for Bastion (repo variable ADMIN_SSH_PUBLIC_KEY)"
  type        = string
}

variable "runner_ip" {
  description = "CI runner IP - Key Vault opened for it during run"
  type        = string
  default     = ""
}

variable "db_password_version" {
  description = "Bump to rotate database password"
  type        = number
  default     = 1
}

variable "vm_size" {
  description = "VM size (policy: global allowed_vm_sizes). CI passes it - scripts/infrastructure.sh"
  type        = string
  default     = "Standard_D2als_v7"
}

variable "bastion_enabled" {
  description = "Bastion Developer - free, region-limited"
  type        = bool
  default     = true
}

variable "monitoring_location" {
  description = "Application Insights region - MUST be in global allowed_locations"
  type        = string
  default     = "centralus"
}

variable "availability_test" {
  description = "External site probe (~$1.5/month)"
  type        = bool
  default     = true
}
