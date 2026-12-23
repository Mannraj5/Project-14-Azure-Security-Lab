# Run once from my PC. Holds what must outlive a lab session: the Terraform state, the
# identity GitHub Actions signs in with, and the budget.

provider "azurerm" {
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.AlertsManagement",
    "Microsoft.Compute",
    "microsoft.insights", # lower case, as Azure returns it; otherwise Terraform silently skips it
    "Microsoft.KeyVault",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.PolicyInsights",
    "Microsoft.Security",
    "Microsoft.Storage",
  ]
  storage_use_azuread = true
  features {}
}

locals {
  tags = {
    Owner     = var.owner
    Project   = "p14-azure-security-lab"
    ManagedBy = "terraform-bootstrap"
  }
  github_subject = "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}"
}

data "azurerm_subscription" "current" {
  subscription_id = var.subscription_id
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_resource_group" "bootstrap" {
  name     = "p14-bootstrap-rg"
  location = var.location
  tags     = local.tags

  lifecycle {
    precondition {
      condition     = data.azurerm_subscription.current.display_name == var.expected_subscription_name
      error_message = "Wrong subscription. This lab only deploys to '${var.expected_subscription_name}'."
    }
  }
}

# --- Terraform state -------------------------------------------------------

# Reachable from the internet because GitHub's runners and my PC have no fixed address.
# Entra sign-in is the lock: account keys are off and public blobs are impossible.
#trivy:ignore:AZU-0012
#trivy:ignore:AZU-0057
#trivy:ignore:AZU-0058
#trivy:ignore:AZU-0060
resource "azurerm_storage_account" "state" {
  #checkov:skip=CKV_AZURE_206:S-01 locally redundant storage; the data can be recreated
  #checkov:skip=CKV2_AZURE_1:S-02 Microsoft-managed keys, encrypted twice; no customer key to pay for and rotate
  #checkov:skip=CKV2_AZURE_33:S-03 private endpoints are billed by the hour
  #checkov:skip=CKV_AZURE_33:S-04 the queue service is not used
  #checkov:skip=CKV_AZURE_59:S-05 GitHub runners have no fixed address; Entra sign-in is the lock
  name                              = "p14tfstate${random_string.suffix.result}"
  resource_group_name               = azurerm_resource_group.bootstrap.name
  location                          = var.location
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  shared_access_key_enabled         = false
  local_user_enabled                = false
  infrastructure_encryption_enabled = true
  allow_nested_items_to_be_public   = false
  default_to_oauth_authentication   = true
  cross_tenant_replication_enabled  = false
  tags                              = local.tags

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 30
    }
    container_delete_retention_policy {
      days = 30
    }
  }
}

resource "azurerm_storage_container" "state" {
  #checkov:skip=CKV2_AZURE_21:S-06 the log workspace is part of the lab and does not exist yet at this point
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

resource "azurerm_role_assignment" "admin_state" {
  scope                = azurerm_storage_container.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.admin_object_id
  principal_type       = "User"
}

# --- GitHub Actions identity (no client secret) ----------------------------

# A managed identity, not an app registration: it lives in my subscription, so nothing has
# to be registered in the university's directory.
resource "azurerm_user_assigned_identity" "github_plan" {
  name                = "p14-github-plan"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = var.location
  tags                = local.tags
}

# Exact subjects only: the main branch and this repo's own pull requests.
resource "azurerm_federated_identity_credential" "github" {
  for_each = {
    main         = "${local.github_subject}:ref:refs/heads/main"
    pull-request = "${local.github_subject}:pull_request"
  }

  name                      = "github-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.github_plan.id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = each.value
}

# CI can look, not touch: every apply runs from my PC.
resource "azurerm_role_assignment" "github_reader" {
  scope                = "/subscriptions/${var.subscription_id}"
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.github_plan.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "github_state_reader" {
  scope                = azurerm_storage_container.state.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.github_plan.principal_id
  principal_type       = "ServicePrincipal"
}

# --- Encryption at host ----------------------------------------------------

# Off by default for every subscription; needed before a VM can use it. Can take 15 minutes.
resource "azurerm_resource_provider_feature_registration" "encryption_at_host" {
  provider_name = "Microsoft.Compute"
  name          = "EncryptionAtHost"
}

# --- Budget ----------------------------------------------------------------

# Created by hand first, because the alert had to exist before anything could cost money.
import {
  to = azurerm_consumption_budget_subscription.monthly
  id = "/subscriptions/${var.subscription_id}/providers/Microsoft.Consumption/budgets/p14-monthly-budget"
}

resource "azurerm_consumption_budget_subscription" "monthly" {
  name            = "p14-monthly-budget"
  subscription_id = "/subscriptions/${var.subscription_id}"
  amount          = 30 # A$ per month
  time_grain      = "Monthly"

  time_period {
    start_date = "2026-12-01T00:00:00Z"
    end_date   = "2028-11-30T00:00:00Z"
  }

  dynamic "notification" {
    for_each = [50, 100]
    content {
      threshold      = notification.value
      operator       = "GreaterThan"
      threshold_type = "Actual"
      contact_emails = [var.budget_alert_email]
    }
  }
}
