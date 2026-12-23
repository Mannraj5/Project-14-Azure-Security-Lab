mock_provider "azurerm" {
  mock_resource "azurerm_policy_definition" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policyDefinitions/p14-deny-public-ip" }
  }
  mock_resource "azurerm_policy_set_definition" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policySetDefinitions/p14-guardrails" }
  }
}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
}

run "assignment_is_enforced" {
  assert {
    condition     = azurerm_subscription_policy_assignment.guardrails.enforce
    error_message = "The assignment must be enforced, not report-only."
  }
}

run "storage_rules_deny_instead_of_audit" {
  assert {
    condition = alltrue([
      for r in azurerm_policy_set_definition.guardrails.policy_definition_reference :
      jsondecode(r.parameter_values).effect.value == "Deny"
      if startswith(r.reference_id, "storage-")
    ])
    error_message = "Storage policies default to Audit; the initiative must set Deny."
  }
}

run "only_australia_east" {
  assert {
    condition = alltrue([
      for r in azurerm_policy_set_definition.guardrails.policy_definition_reference :
      jsondecode(r.parameter_values).listOfAllowedLocations.value == ["australiaeast"]
      if startswith(r.reference_id, "allowed-locations-")
    ])
    error_message = "Only australiaeast may be allowed by default."
  }
}

run "each_tag_covers_resources_and_groups" {
  variables {
    required_tags = ["Owner", "Project", "CostCentre"]
  }
  assert {
    condition     = length([for r in azurerm_policy_set_definition.guardrails.policy_definition_reference : r if startswith(r.reference_id, "tag-")]) == 6
    error_message = "Three tags must give six rules: resources and groups for each."
  }
}

run "public_ip_policy_denies" {
  assert {
    condition     = jsondecode(azurerm_policy_definition.deny_public_ip.policy_rule).then.effect == "deny"
    error_message = "The public IP policy must deny."
  }
}

run "rejects_empty_region_list" {
  command = plan
  variables {
    allowed_locations = []
  }
  expect_failures = [var.allowed_locations]
}

run "rejects_bad_subscription_id" {
  command = plan
  variables {
    subscription_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
  }
  expect_failures = [var.subscription_id]
}
