output "workspace_id" {
  value = azurerm_log_analytics_workspace.this.id
}

output "workspace_name" {
  value = azurerm_log_analytics_workspace.this.name
}

output "rule_names" {
  value = [for r in azurerm_monitor_scheduled_query_rules_alert_v2.rule : r.name]
}
