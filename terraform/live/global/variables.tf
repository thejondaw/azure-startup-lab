variable "subscription_id" {
  description = "Azure subscription"
  type        = string
}

variable "location" {
  description = "Region for ALL resources (Bastion Developer & free tier available)"
  type        = string
}

variable "monitoring_location" {
  description = "Extra allowed region - Application Insights (NOT in every region)"
  type        = string
  default     = "centralus"
}

variable "github_oidc_subject_prefix" {
  description = "GitHub OIDC subject prefix: repo:<owner>/<repo> (or immutable form)"
  type        = string
}

variable "state_storage_account_id" {
  description = "Terraform state account (created by bootstrap)"
  type        = string
}

variable "alert_email" {
  description = "Alerts, budget & Defender notifications. Empty = NO email"
  type        = string
  default     = ""
  sensitive   = true
}

variable "monthly_budget" {
  description = "Subscription budget, USD"
  type        = number
  default     = 10
}

variable "allowed_vm_sizes" {
  description = "Policy: VM sizes allowed in prod - cost guard"
  type        = list(string)
  default     = ["Standard_B1s", "Standard_B2ats_v2", "Standard_B2pts_v2", "Standard_B1ms"]
}

variable "compliance_initiative" {
  description = "Built-in initiative assigned in audit mode -> Defender regulatory compliance"
  type        = string
  default     = "CIS Microsoft Azure Foundations Benchmark v2.0.0"
}
