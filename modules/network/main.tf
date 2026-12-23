# A private network: nothing comes in from the internet, and the only way out is to
# Key Vault and Storage through service endpoints (free, no NAT gateway needed).

resource "azurerm_virtual_network" "this" {
  name                = "${var.name_prefix}-vnet"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.address_space]
  tags                = var.tags
}

resource "azurerm_subnet" "workload" {
  name                            = "workload"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [cidrsubnet(var.address_space, 8, 1)]
  default_outbound_access_enabled = false

  service_endpoint {
    service = "Microsoft.KeyVault"
  }
  service_endpoint {
    service = "Microsoft.Storage"
  }
}

resource "azurerm_network_security_group" "workload" {
  name                = "${var.name_prefix}-workload-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

locals {
  # Azure's default rules allow all traffic inside the VNet and all outbound internet.
  # These override both.
  rules = {
    deny-all-inbound   = { priority = 4096, direction = "Inbound", access = "Deny", protocol = "*", port = "*", destination = "*" }
    allow-keyvault-out = { priority = 100, direction = "Outbound", access = "Allow", protocol = "Tcp", port = "443", destination = "AzureKeyVault" }
    allow-storage-out  = { priority = 110, direction = "Outbound", access = "Allow", protocol = "Tcp", port = "443", destination = "Storage" }
    deny-internet-out  = { priority = 4096, direction = "Outbound", access = "Deny", protocol = "*", port = "*", destination = "Internet" }
  }
}

resource "azurerm_network_security_rule" "workload" {
  for_each = local.rules

  name                        = each.key
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.workload.name
  priority                    = each.value.priority
  direction                   = each.value.direction
  access                      = each.value.access
  protocol                    = each.value.protocol
  source_port_range           = "*"
  destination_port_range      = each.value.port
  source_address_prefix       = "*"
  destination_address_prefix  = each.value.destination
}

resource "azurerm_subnet_network_security_group_association" "workload" {
  subnet_id                 = azurerm_subnet.workload.id
  network_security_group_id = azurerm_network_security_group.workload.id
}
