output "alert_names" {
  description = "Created alerts"
  value = concat(
    [for alert in azurerm_monitor_metric_alert.main : alert.name],
    [azurerm_monitor_scheduled_query_rules_alert_v2.api_errors.name],
    [for alert in azurerm_monitor_metric_alert.site_down : alert.name],
  )
}
