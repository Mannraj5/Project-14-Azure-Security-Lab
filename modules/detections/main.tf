# Activity log -> Log Analytics -> one scheduled KQL alert per file in detections/.

resource "azurerm_log_analytics_workspace" "this" {
  name                = "${var.name_prefix}-law"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = var.daily_quota_gb

  # Terraform stores the workspace keys in its state. Off = those keys are useless.
  local_authentication_enabled = false
  tags                         = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "p14-activity-log"
  target_resource_id         = "/subscriptions/${var.subscription_id}"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  dynamic "enabled_log" {
    for_each = toset(["Administrative", "Security", "Policy", "Alert"])
    content {
      category = enabled_log.value
    }
  }
}

resource "azurerm_monitor_action_group" "email" {
  count = var.alert_email == "" ? 0 : 1

  name                = "${var.name_prefix}-alerts"
  resource_group_name = var.resource_group_name
  short_name          = "p14alerts"
  tags                = var.tags

  email_receiver {
    name                    = "owner"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

locals {
  rules = yamldecode(file("${var.rules_path}/rules.yaml"))
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "rule" {
  for_each = local.rules

  name                 = "p14-${each.key}"
  display_name         = "P14: ${each.value.title}"
  description          = "${each.value.why} ATT&CK: ${join(", ", each.value.attack)}"
  location             = var.location
  resource_group_name  = var.resource_group_name
  scopes               = [azurerm_log_analytics_workspace.this.id]
  severity             = each.value.severity
  evaluation_frequency = "PT15M" # a 5-minute check costs three times as much
  # Twice the frequency, so an event that arrives late is still inside a window. The overlap
  # would raise the same event twice, so the alert is stateful: it fires once, then resolves.
  window_duration         = "PT30M"
  auto_mitigation_enabled = true
  # The tables only exist once the first log has arrived.
  skip_query_validation = true
  tags                  = var.tags

  criteria {
    query                   = file("${var.rules_path}/${each.key}.kql")
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  dynamic "action" {
    for_each = azurerm_monitor_action_group.email
    content {
      action_groups = [action.value.id]
    }
  }
}
