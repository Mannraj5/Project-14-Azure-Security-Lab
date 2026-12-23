# One small VM that reads a secret and writes a blob with its own managed identity.
# No password, key or connection string exists anywhere in the code, the state or CI.

resource "azurerm_user_assigned_identity" "vm" {
  name                = "${var.name_prefix}-vm-id"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# --- Key Vault -------------------------------------------------------------

resource "azurerm_key_vault" "this" {
  #checkov:skip=CKV2_AZURE_32:S-03 private endpoints are billed by the hour; a service endpoint and firewall are used
  name                          = "${var.name_prefix}-kv-${var.unique_suffix}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  tenant_id                     = var.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  soft_delete_retention_days    = 7
  purge_protection_enabled      = var.hardened
  public_network_access_enabled = true # needed for service endpoints; network_acls decides who gets in
  tags                          = var.tags

  network_acls {
    default_action             = var.hardened ? "Deny" : "Allow"
    bypass                     = "None"
    virtual_network_subnet_ids = var.hardened ? [var.subnet_id] : []
    ip_rules                   = var.hardened ? var.admin_ip_rules : []
  }
}

resource "azurerm_role_assignment" "secret_admin" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.secret_admin_object_id
  principal_type       = "User"
}

# Read secrets only: it can't list keys, write secrets or change the vault.
resource "azurerm_role_assignment" "vm_reads_secrets" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.vm.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_monitor_diagnostic_setting" "vault" {
  name                           = "to-log-analytics"
  target_resource_id             = azurerm_key_vault.this.id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category = "AuditEvent"
  }
}

# --- Storage ---------------------------------------------------------------

#trivy:ignore:AZU-0010
#trivy:ignore:AZU-0057
#trivy:ignore:AZU-0058
#trivy:ignore:AZU-0060
resource "azurerm_storage_account" "data" {
  #checkov:skip=CKV_AZURE_206:S-01 locally redundant storage; the data can be recreated
  #checkov:skip=CKV2_AZURE_1:S-02 Microsoft-managed keys, encrypted twice; no customer key to pay for and rotate
  #checkov:skip=CKV2_AZURE_33:S-03 private endpoints are billed by the hour
  #checkov:skip=CKV_AZURE_33:S-04 the queue service is not used
  #checkov:skip=CKV_AZURE_59:S-07 a service endpoint needs the public endpoint; its firewall lets in one subnet
  #checkov:skip=CKV_AZURE_36:S-08 no Microsoft service needs this data, so none gets a way around the firewall
  #checkov:skip=CKV2_AZURE_40:S-09 account keys are off when hardened; the scanner cannot follow the variable
  #checkov:skip=CKV2_AZURE_41:S-09 a SAS expiry is set below; same variable, same scanner limit
  name                              = "p14data${var.unique_suffix}"
  location                          = var.location
  resource_group_name               = var.resource_group_name
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  allow_nested_items_to_be_public   = false # the guardrail policy refuses anything else
  shared_access_key_enabled         = !var.hardened
  local_user_enabled                = false
  infrastructure_encryption_enabled = true
  default_to_oauth_authentication   = true
  cross_tenant_replication_enabled  = false
  tags                              = var.tags

  sas_policy {
    expiration_period = "00.01:00:00" # one hour; only matters while account keys are on
    expiration_action = "Block"
  }

  blob_properties {
    versioning_enabled = var.hardened
    delete_retention_policy {
      days = 7
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  network_rules {
    default_action             = var.hardened ? "Deny" : "Allow"
    bypass                     = ["None"]
    virtual_network_subnet_ids = var.hardened ? [var.subnet_id] : []
  }
}

resource "azurerm_storage_container" "reports" {
  #checkov:skip=CKV2_AZURE_21:S-10 logged by the diagnostic setting below, which this check does not look at
  name                  = "reports"
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
}

resource "azurerm_monitor_diagnostic_setting" "blobs" {
  name                       = "to-log-analytics"
  target_resource_id         = "${azurerm_storage_account.data.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = toset(["StorageRead", "StorageWrite", "StorageDelete"])
    content {
      category = enabled_log.value
    }
  }
}

# Scoped to one container, not the whole account.
resource "azurerm_role_assignment" "vm_writes_reports" {
  scope                = azurerm_storage_container.reports.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.vm.principal_id
  principal_type       = "ServicePrincipal"
}

# --- VM --------------------------------------------------------------------

#trivy:ignore:AZU-0068
resource "azurerm_network_interface" "vm" {
  name                = "${var.name_prefix}-vm-nic"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "this" {
  #checkov:skip=CKV_AZURE_50:S-12 Run Command and platform patching use extensions, and are the only way to manage this VM
  name                            = "${var.name_prefix}-vm"
  location                        = var.location
  resource_group_name             = var.resource_group_name
  size                            = var.vm_size
  admin_username                  = "labadmin"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.vm.id]
  secure_boot_enabled             = true
  vtpm_enabled                    = true
  encryption_at_host_enabled      = var.hardened
  patch_mode                      = var.hardened ? "AutomaticByPlatform" : "ImageDefault"
  patch_assessment_mode           = var.hardened ? "AutomaticByPlatform" : "ImageDefault"
  tags                            = var.tags

  admin_ssh_key {
    username   = "labadmin"
    public_key = var.ssh_public_key
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.vm.id]
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}
