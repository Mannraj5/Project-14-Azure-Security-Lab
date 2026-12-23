output "resource_group" {
  value = azurerm_resource_group.lab.name
}

output "vm_name" {
  value = module.workload.vm_name
}

output "vm_identity_client_id" {
  value = module.workload.vm_identity_client_id
}

output "key_vault_name" {
  value = module.workload.key_vault_name
}

output "storage_account_name" {
  value = module.workload.storage_account_name
}

output "log_analytics_workspace" {
  value = module.detections.workspace_name
}

output "hardened" {
  value = var.hardened
}
