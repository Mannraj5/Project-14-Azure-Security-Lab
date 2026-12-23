# Depends on the NSG association, so nothing joins the subnet before it is filtered.
output "subnet_id" {
  value      = azurerm_subnet.workload.id
  depends_on = [azurerm_subnet_network_security_group_association.workload, azurerm_network_security_rule.workload]
}
