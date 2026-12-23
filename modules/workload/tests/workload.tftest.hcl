mock_provider "azurerm" {
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/i"
      principal_id = "11111111-1111-1111-1111-111111111111"
      client_id    = "22222222-2222-2222-2222-222222222222"
    }
  }
  mock_resource "azurerm_key_vault" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv" }
  }
  mock_resource "azurerm_storage_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/p14datatest1" }
  }
  mock_resource "azurerm_storage_container" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Storage/storageAccounts/p14datatest1/blobServices/default/containers/reports" }
  }
  mock_resource "azurerm_network_interface" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic" }
  }
}

variables {
  resource_group_name        = "rg"
  location                   = "australiaeast"
  name_prefix                = "p14-test"
  tags                       = { Owner = "test", Project = "test" }
  subnet_id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v/subnets/workload"
  unique_suffix              = "test1"
  tenant_id                  = "33333333-3333-3333-3333-333333333333"
  secret_admin_object_id     = "44444444-4444-4444-4444-444444444444"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
  # The same public key the lab uses; its private half was deleted.
  ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC8j27vG1V9pwz1QFi5Ty4fHjDsWblbpX449nD1Zfk7pa9vJIMPANtQlGxH2oOn2O956zR/PhXIh4dcf5lapa18iUA+iy/F7lTenPUMyIMPmAMNwVFANveyoMkQODEYozcB/0/Km866Bog5R8CR37Nx9XeNcPcTuCPB/V4Hfs6uTQE+PDe6QuPDLgi9tp1CS8dw6AOvPmADLkUizp3LmgCSdJwGAQXqtqC5+3ZlGbY+w1nEOfwXoY4zW1o+9GoTAvgAFN+saPXw4T2UIMSk2NSLYkBynYveKXESslZCd2ZlyLvOIF2U/3PJmvnGH+bxyCWjoveKlZ+TiFTUrdBWU1VTSH80Q6/cNg16N1eDABf71ytcKIlQj8ZYcbu+yGv8o1LKTtmVf4vWqE0Ovh/TWcXDnPj/y90NDI6gE4oXCUKZvWl8kc58P/QcMFeEfmXYjnMDkxpCyvDE7hPPrNbeDEff53f0PJQpbKDJYVdCmtkq7+0QcYb7WxSpe//VJ5H9FT8= p14-no-one-has-the-private-half"
}

run "vm_has_no_public_ip_and_no_password" {
  assert {
    condition     = azurerm_network_interface.vm.ip_configuration[0].public_ip_address_id == null || azurerm_network_interface.vm.ip_configuration[0].public_ip_address_id == ""
    error_message = "The VM must not have a public IP."
  }
  assert {
    condition     = azurerm_linux_virtual_machine.this.disable_password_authentication
    error_message = "Password sign-in must be off."
  }
}

run "hardened_by_default" {
  assert {
    condition     = azurerm_key_vault.this.network_acls[0].default_action == "Deny" && azurerm_key_vault.this.purge_protection_enabled
    error_message = "The vault must be closed to the internet and purge protected."
  }
  assert {
    condition     = azurerm_storage_account.data.network_rules[0].default_action == "Deny" && !azurerm_storage_account.data.shared_access_key_enabled
    error_message = "Storage must be closed to the internet with account keys off."
  }
  assert {
    condition     = azurerm_linux_virtual_machine.this.encryption_at_host_enabled
    error_message = "The VM must use encryption at host."
  }
}

run "vm_identity_is_least_privilege" {
  assert {
    condition     = azurerm_role_assignment.vm_reads_secrets.role_definition_name == "Key Vault Secrets User"
    error_message = "The VM may read secrets, nothing more."
  }
  assert {
    condition     = azurerm_role_assignment.vm_writes_reports.scope == azurerm_storage_container.reports.id
    error_message = "Storage access must be scoped to one container."
  }
}

run "before_picture_still_blocks_public_blobs" {
  variables {
    hardened = false
  }
  assert {
    condition     = !azurerm_storage_account.data.allow_nested_items_to_be_public
    error_message = "Public blobs must stay off even in the before picture."
  }
}

run "blob_access_is_logged" {
  assert {
    condition     = toset([for l in azurerm_monitor_diagnostic_setting.blobs.enabled_log : l.category]) == toset(["StorageRead", "StorageWrite", "StorageDelete"])
    error_message = "Reads, writes and deletes on blobs must be logged."
  }
}

run "vault_audit_log_is_collected" {
  assert {
    condition     = contains([for l in azurerm_monitor_diagnostic_setting.vault.enabled_log : l.category], "AuditEvent")
    error_message = "Vault access must be logged."
  }
}
