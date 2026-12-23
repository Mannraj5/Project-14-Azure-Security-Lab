provider "azurerm" {
  subscription_id = var.subscription_id

  # bootstrap registers the resource providers; this config must also plan with read-only access.
  resource_provider_registrations = "none"
  storage_use_azuread             = true

  features {
    key_vault {
      # The vault is purge protected, so it stays soft-deleted for 7 days after destroy (free).
      purge_soft_delete_on_destroy = false
    }
    resource_group {
      # Teardown must also remove anything Azure added to the lab group by itself.
      prevent_deletion_if_contains_resources = false
    }
  }
}
