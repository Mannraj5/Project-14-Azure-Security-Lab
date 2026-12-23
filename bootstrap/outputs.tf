output "state_storage_account" {
  value = azurerm_storage_account.state.name
}

output "github_client_id" {
  value = azurerm_user_assigned_identity.github_plan.client_id
}

output "tenant_id" {
  value = data.azurerm_subscription.current.tenant_id
}

output "github_subjects" {
  value = [for c in azurerm_federated_identity_credential.github : c.subject]
}
