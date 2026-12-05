terraform {
  # Storage account NOT in Git - init -backend-config (scripts/infrastructure.sh)
  backend "azurerm" {
    resource_group_name = "rg-startup-tfstate"
    container_name      = "tfstate"
    key                 = "prod.tfstate"
    use_azuread_auth    = true
  }
}
