output "assignment_id" {
  value = azurerm_subscription_policy_assignment.guardrails.id
}

output "rule_count" {
  value = length(azurerm_policy_set_definition.guardrails.policy_definition_reference)
}
