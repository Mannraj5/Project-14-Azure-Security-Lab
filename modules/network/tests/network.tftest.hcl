mock_provider "azurerm" {
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/v/subnets/workload" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/networkSecurityGroups/n" }
  }
}

variables {
  resource_group_name = "rg"
  location            = "australiaeast"
  name_prefix         = "p14-test"
  tags                = { Owner = "test", Project = "test" }
}

run "no_inbound_allowed" {
  assert {
    condition     = length([for r in azurerm_network_security_rule.workload : r if r.direction == "Inbound" && r.access == "Allow"]) == 0
    error_message = "No inbound allow rule may exist."
  }
  assert {
    condition     = azurerm_network_security_rule.workload["deny-all-inbound"].source_address_prefix == "*"
    error_message = "The inbound deny must cover every source."
  }
}

run "outbound_only_to_key_vault_and_storage" {
  assert {
    condition     = toset([for r in azurerm_network_security_rule.workload : r.destination_address_prefix if r.direction == "Outbound" && r.access == "Allow"]) == toset(["AzureKeyVault", "Storage"])
    error_message = "Outbound may only reach Key Vault and Storage."
  }
  assert {
    condition     = azurerm_subnet.workload.default_outbound_access_enabled == false
    error_message = "Azure's default outbound internet access must be off."
  }
}

run "subnet_is_filtered" {
  assert {
    condition     = azurerm_subnet_network_security_group_association.workload.subnet_id == azurerm_subnet.workload.id
    error_message = "The NSG must be attached to the workload subnet."
  }
}
