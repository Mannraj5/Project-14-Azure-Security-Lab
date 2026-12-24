mock_provider "azurerm" {
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law" }
  }
  mock_resource "azurerm_monitor_action_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag" }
  }
}

variables {
  resource_group_name = "rg"
  location            = "australiaeast"
  name_prefix         = "p14-test"
  tags                = { Owner = "test", Project = "test" }
  subscription_id     = "00000000-0000-0000-0000-000000000000"
  rules_path          = "../../detections"
}

run "every_kql_file_becomes_a_rule" {
  assert {
    condition     = toset(keys(azurerm_monitor_scheduled_query_rules_alert_v2.rule)) == toset([for f in fileset("../../detections", "*.kql") : trimsuffix(f, ".kql")])
    error_message = "rules.yaml and the .kql files must match one to one."
  }
}

run "window_is_longer_than_the_frequency" {
  assert {
    condition     = alltrue([for r in azurerm_monitor_scheduled_query_rules_alert_v2.rule : r.evaluation_frequency == "PT15M" && r.window_duration == "PT30M" && r.auto_mitigation_enabled])
    error_message = "Needs an overlap for late events, and a stateful alert so the overlap does not fire twice."
  }
}

run "control_plane_log_is_collected" {
  assert {
    condition     = contains([for l in azurerm_monitor_diagnostic_setting.activity_log.enabled_log : l.category], "Administrative")
    error_message = "Four of the five rules read the Administrative category."
  }
}

run "no_email_no_action_group" {
  assert {
    condition     = length(azurerm_monitor_action_group.email) == 0
    error_message = "Without an address there must be no action group."
  }
}

run "refuses_large_quota" {
  command = plan
  variables {
    daily_quota_gb = 5
  }
  expect_failures = [var.daily_quota_gb]
}

run "workspace_keys_are_off" {
  assert {
    condition     = azurerm_log_analytics_workspace.this.local_authentication_enabled == false
    error_message = "The workspace keys sit in the Terraform state, so they must not work."
  }
}
