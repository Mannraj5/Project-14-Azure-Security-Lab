locals {
  name_prefix = "p14-lab"
  tags = {
    Owner     = var.owner
    Project   = "p14-azure-security-lab"
    ManagedBy = "terraform"
  }
}

data "azurerm_subscription" "current" {
  subscription_id = var.subscription_id
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_resource_group" "lab" {
  name     = "${local.name_prefix}-rg"
  location = var.location
  tags     = local.tags

  lifecycle {
    precondition {
      condition     = data.azurerm_subscription.current.display_name == var.expected_subscription_name
      error_message = "Wrong subscription. This lab only deploys to '${var.expected_subscription_name}'."
    }
  }
}

module "guardrails" {
  source = "../../modules/guardrails"

  subscription_id   = var.subscription_id
  allowed_locations = [var.location]

  # Policies cover the whole subscription, so wait for the subscription name check.
  depends_on = [azurerm_resource_group.lab]
}

module "detections" {
  source = "../../modules/detections"

  resource_group_name = azurerm_resource_group.lab.name
  location            = var.location
  name_prefix         = local.name_prefix
  tags                = local.tags
  subscription_id     = var.subscription_id
  rules_path          = "${path.module}/../../detections"
  alert_email         = var.alert_email
}

module "network" {
  source = "../../modules/network"

  resource_group_name = azurerm_resource_group.lab.name
  location            = var.location
  name_prefix         = local.name_prefix
  tags                = local.tags
}

module "workload" {
  source = "../../modules/workload"

  resource_group_name        = azurerm_resource_group.lab.name
  location                   = var.location
  name_prefix                = local.name_prefix
  tags                       = local.tags
  subnet_id                  = module.network.subnet_id
  unique_suffix              = random_string.suffix.result
  tenant_id                  = data.azurerm_subscription.current.tenant_id
  secret_admin_object_id     = var.secret_admin_object_id
  ssh_public_key             = trimspace(file("${path.module}/keys/vm-nologin.pub"))
  log_analytics_workspace_id = module.detections.workspace_id
  hardened                   = var.hardened
  admin_ip_rules             = var.admin_ip_rules
}

# Free. Defender for Cloud mails this address (and the subscription owner) about serious findings.
resource "azurerm_security_center_contact" "lab" {
  #checkov:skip=CKV_AZURE_131:S-13 the address comes from a private variable the scanner sees as empty
  #checkov:skip=CKV_AZURE_20:S-14 no phone number on purpose, email is enough for a lab
  count = var.hardened && var.alert_email != "" ? 1 : 0

  name                = "default"
  email               = var.alert_email
  alert_notifications = true
  alerts_to_admins    = true
}
