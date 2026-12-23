output "vm_name" {
  value = azurerm_linux_virtual_machine.this.name
}

output "vm_identity_client_id" {
  value = azurerm_user_assigned_identity.vm.client_id
}

output "key_vault_name" {
  value = azurerm_key_vault.this.name
}

output "storage_account_name" {
  value = azurerm_storage_account.data.name
}
