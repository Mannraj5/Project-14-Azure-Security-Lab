# Preventive guardrails: a bad request is refused by Azure itself, whoever sends it.
# Closest AWS equivalent: the service control policies in my identity lab.

locals {
  builtin = "/providers/Microsoft.Authorization/policyDefinitions"

  # Built-in policies, IDs checked against Azure.
  allowed_locations_resources = "${local.builtin}/e56962a6-4747-49cd-b67b-bf8b01975c4c"
  allowed_locations_groups    = "${local.builtin}/e765b5de-1225-4ba3-bd56-1ac6695af988"
  require_tag_resources       = "${local.builtin}/871b6d14-10aa-478d-b590-94f262ecfa99"
  require_tag_groups          = "${local.builtin}/96670d01-0a4d-4649-9c89-2d3abc0a5025"
  storage_no_public_access    = "${local.builtin}/4fa4b6c0-31ca-4c0d-b10d-24b96f62a751"
  storage_https_only          = "${local.builtin}/404c3081-a854-4457-ae30-26a93ef643f9"

  tag_references = merge(
    { for t in var.required_tags : "tag-${lower(t)}-resources" => { id = local.require_tag_resources, tag = t } },
    { for t in var.required_tags : "tag-${lower(t)}-groups" => { id = local.require_tag_groups, tag = t } },
  )
}

# Custom policy: no built-in simply refuses every public IP address.
resource "azurerm_policy_definition" "deny_public_ip" {
  name         = "p14-deny-public-ip"
  display_name = "P14: Public IP addresses are not allowed"
  description  = "Nothing in this lab is reached from the internet, so public IPs are refused."
  policy_type  = "Custom"
  mode         = "All"
  metadata     = jsonencode({ category = "Network", version = "1.0.0" })

  policy_rule = jsonencode({
    "if" = { # quoted, or Checkov cannot parse this file and skips it
      field = "type"
      in = [
        "Microsoft.Network/publicIPAddresses",
        "Microsoft.Network/publicIPPrefixes",
      ]
    }
    "then" = { effect = "deny" }
  })
}

resource "azurerm_policy_set_definition" "guardrails" {
  name         = "p14-guardrails"
  display_name = "P14: Landing zone guardrails"
  description  = "Region, tags, storage and public IP rules for the lab subscription."
  policy_type  = "Custom"
  metadata     = jsonencode({ category = "Landing zone", version = "1.0.0" })

  policy_definition_reference {
    reference_id         = "allowed-locations-resources"
    policy_definition_id = local.allowed_locations_resources
    parameter_values     = jsonencode({ listOfAllowedLocations = { value = var.allowed_locations } })
  }

  policy_definition_reference {
    reference_id         = "allowed-locations-groups"
    policy_definition_id = local.allowed_locations_groups
    parameter_values     = jsonencode({ listOfAllowedLocations = { value = var.allowed_locations } })
  }

  # Both storage built-ins default to Audit, which only reports. Deny refuses the request.
  policy_definition_reference {
    reference_id         = "storage-no-public-access"
    policy_definition_id = local.storage_no_public_access
    parameter_values     = jsonencode({ effect = { value = "Deny" } })
  }

  policy_definition_reference {
    reference_id         = "storage-https-only"
    policy_definition_id = local.storage_https_only
    parameter_values     = jsonencode({ effect = { value = "Deny" } })
  }

  policy_definition_reference {
    reference_id         = "no-public-ip"
    policy_definition_id = azurerm_policy_definition.deny_public_ip.id
  }

  dynamic "policy_definition_reference" {
    for_each = local.tag_references
    content {
      reference_id         = policy_definition_reference.key
      policy_definition_id = policy_definition_reference.value.id
      parameter_values     = jsonencode({ tagName = { value = policy_definition_reference.value.tag } })
    }
  }
}

resource "azurerm_subscription_policy_assignment" "guardrails" {
  name                 = "p14-guardrails"
  display_name         = "P14: Landing zone guardrails"
  subscription_id      = "/subscriptions/${var.subscription_id}"
  policy_definition_id = azurerm_policy_set_definition.guardrails.id
  enforce              = true
  not_scopes           = [for rg in var.excluded_resource_groups : "/subscriptions/${var.subscription_id}/resourceGroups/${rg}"]

  non_compliance_message {
    content = "Blocked by the P14 landing zone guardrails. See modules/guardrails in the repo."
  }
}
