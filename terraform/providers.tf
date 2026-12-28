terraform {
  required_version = ">= 1.9.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
  backend "azurerm" {
    use_oidc         = true
    use_azuread_auth = true
    container_name   = "tfstate"
    key              = "mslab.tfstate"
    # storage_account_name comes from -backend-config in the pipeline
  }
}

provider "azurerm" {
  features {}
  # Providers are registered once by scripts/bootstrap-azure.sh;
  # the pipeline identity has no subscription-level rights.
  resource_provider_registrations = "none"
}
