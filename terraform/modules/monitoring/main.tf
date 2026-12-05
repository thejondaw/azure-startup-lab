# Alerts -> action group (email): site down, VM, database, API errors
# Metric alerts ~$0.10/month each, log alert ~$0.50, availability test ~$1.5

locals {
  metric_alerts = {
    vm-down = {
      scope       = var.vm_id, namespace = "Microsoft.Compute/virtualMachines", metric = "VmAvailabilityMetric"
      aggregation = "Average", operator = "LessThan", threshold = 1, severity = 0
      description = "VM is not running"
    }
    vm-cpu = {
      scope       = var.vm_id, namespace = "Microsoft.Compute/virtualMachines", metric = "Percentage CPU"
      aggregation = "Average", operator = "GreaterThan", threshold = 80, severity = 2
      description = "VM CPU > 80% - burst credits run out"
    }
    vm-memory = {
      scope       = var.vm_id, namespace = "Microsoft.Compute/virtualMachines", metric = "Available Memory Bytes"
      aggregation = "Average", operator = "LessThan", threshold = 104857600, severity = 2
      description = "VM free memory < 100 MB"
    }
    db-down = {
      scope       = var.database_id, namespace = "Microsoft.DBforPostgreSQL/flexibleServers", metric = "is_db_alive"
      aggregation = "Minimum", operator = "LessThan", threshold = 1, severity = 0
      description = "PostgreSQL is down"
    }
    db-cpu = {
      scope       = var.database_id, namespace = "Microsoft.DBforPostgreSQL/flexibleServers", metric = "cpu_percent"
      aggregation = "Average", operator = "GreaterThan", threshold = 80, severity = 2
      description = "PostgreSQL CPU > 80%"
    }
    db-storage = {
      scope       = var.database_id, namespace = "Microsoft.DBforPostgreSQL/flexibleServers", metric = "storage_percent"
      aggregation = "Maximum", operator = "GreaterThan", threshold = 80, severity = 1
      description = "PostgreSQL storage > 80% - auto-grow is OFF"
    }
  }
}

resource "azurerm_monitor_metric_alert" "main" {
  for_each = local.metric_alerts

  name                = "alert-${var.name}-${each.key}"
  resource_group_name = var.resource_group_name
  scopes              = [each.value.scope]
  description         = each.value.description
  severity            = each.value.severity
  frequency           = "PT5M"
  window_size         = "PT15M"
  tags                = var.tags

  criteria {
    metric_namespace = each.value.namespace
    metric_name      = each.value.metric
    aggregation      = each.value.aggregation
    operator         = each.value.operator
    threshold        = each.value.threshold
  }

  action {
    action_group_id = var.action_group_id
  }
}

# App can't report errors itself - read them from container logs (syslog local0)
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "api_errors" {
  name                 = "alert-${var.name}-api-errors"
  location             = var.location
  resource_group_name  = var.resource_group_name
  scopes               = [var.log_analytics_workspace_id]
  description          = "API can't reach database"
  severity             = 1
  evaluation_frequency = "PT15M"
  window_duration      = "PT15M"
  tags                 = var.tags

  criteria {
    query                   = <<-KQL
      Syslog
      | where Facility == "local0" and ProcessName has "api"
      | where SyslogMessage has_any ("Error acquiring client", "Error executing query")
    KQL
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [var.action_group_id]
  }
}

# Site down = what users see: DNS, TLS, Caddy, web, api, database in one probe
resource "azurerm_application_insights" "main" {
  count = var.availability_test ? 1 : 0

  name                = "appi-${var.name}"
  location            = var.availability_region
  resource_group_name = var.resource_group_name
  workspace_id        = var.log_analytics_workspace_id
  application_type    = "web"
  tags                = var.tags
}

resource "azurerm_application_insights_standard_web_test" "site" {
  count = var.availability_test ? 1 : 0

  name                    = "webtest-${var.name}"
  location                = var.availability_region # Same as Application Insights
  resource_group_name     = var.resource_group_name
  application_insights_id = azurerm_application_insights.main[0].id
  geo_locations           = [var.availability_location]
  frequency               = 900
  retry_enabled           = true
  tags                    = var.tags

  request {
    url = var.site_url
  }

  validation_rules {
    expected_status_code        = 200
    ssl_check_enabled           = true
    ssl_cert_remaining_lifetime = 7

    content {
      content_match = "Welcome" # Page with time from database
    }
  }

  lifecycle {
    ignore_changes = [tags] # Azure adds hidden-link tag
  }
}

resource "azurerm_monitor_metric_alert" "site_down" {
  count = var.availability_test ? 1 : 0

  name                = "alert-${var.name}-site-down"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights_standard_web_test.site[0].id, azurerm_application_insights.main[0].id]
  description         = "Site doesn't answer with page from database"
  severity            = 0
  tags                = var.tags

  application_insights_web_test_location_availability_criteria {
    web_test_id           = azurerm_application_insights_standard_web_test.site[0].id
    component_id          = azurerm_application_insights.main[0].id
    failed_location_count = 1
  }

  action {
    action_group_id = var.action_group_id
  }
}
