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

variable "action_group_id" {
  description = "Alert receivers (global layer)"
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Logs for log alerts & Application Insights"
  type        = string
}

variable "vm_id" {
  description = "App VM"
  type        = string
}

variable "database_id" {
  description = "PostgreSQL server"
  type        = string
}

variable "site_url" {
  description = "Public URL for availability test"
  type        = string
}

variable "availability_test" {
  description = "Probe site from outside every 15 min (~$1.5/month)"
  type        = bool
  default     = true
}

variable "availability_region" {
  description = "Azure region for Application Insights - NOT in every region (westcentralus lacks it)"
  type        = string
}

variable "availability_location" {
  description = "Probe location ID (us-il-ch1-azr = Chicago)"
  type        = string
  default     = "us-il-ch1-azr"
}

variable "tags" {
  description = "Tags for all resources"
  type        = map(string)
  default     = {}
}
