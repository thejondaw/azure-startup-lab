# Tests - Monitoring module (mocked Azure, "terraform test" in modules/monitoring)

mock_provider "azurerm" {}

variables {
  name                       = "startup-test"
  resource_group_name        = "rg-test"
  location                   = "westcentralus"
  availability_region        = "westus2"
  action_group_id            = "/subscriptions/0/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag"
  log_analytics_workspace_id = "/subscriptions/0/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
  vm_id                      = "/subscriptions/0/resourceGroups/rg-test/providers/Microsoft.Compute/virtualMachines/vm"
  database_id                = "/subscriptions/0/resourceGroups/rg-test/providers/Microsoft.DBforPostgreSQL/flexibleServers/psql"
  site_url                   = "https://startup-test.westus.cloudapp.azure.com/"
}

# Test - Down alerts for every tier
run "coverage" {
  command = plan

  assert {
    condition     = alltrue([for key in ["vm-down", "db-down", "db-storage"] : contains(keys(azurerm_monitor_metric_alert.main), key)])
    error_message = "VM & database down alerts required."
  }

  assert {
    condition     = length(azurerm_monitor_metric_alert.site_down) == 1
    error_message = "Site down alert required by default."
  }
}

# Test - Availability test is optional (cost)
run "without_availability_test" {
  command = plan

  variables {
    availability_test = false
  }

  assert {
    condition     = length(azurerm_application_insights.main) == 0 && length(azurerm_monitor_metric_alert.site_down) == 0
    error_message = "Availability test must be removable."
  }
}
