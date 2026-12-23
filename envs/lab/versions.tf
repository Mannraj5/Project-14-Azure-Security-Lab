terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }

  # Partial config: names come from backend.hcl locally and from -backend-config in CI.
  # Entra sign-in only; the state account has no usable keys.
  backend "azurerm" {
    key              = "lab.tfstate"
    use_azuread_auth = true
  }
}
