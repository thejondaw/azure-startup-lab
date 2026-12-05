provider "azurerm" {
  features {
    application_insights {
      disable_generated_rule = true # NO Smart Detection rules outside Terraform - block RG deletion
    }
    key_vault {
      purge_soft_delete_on_destroy = false # CI has NO subscription-wide purge right; new name every apply
    }
  }
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none" # CI scoped to resource group - registered by bootstrap
}
