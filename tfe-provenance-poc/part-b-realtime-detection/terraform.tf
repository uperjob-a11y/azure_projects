###############################################################################
# terraform.tf — TFE backend configuration for real-time detection
###############################################################################

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }

  cloud {
    organization = "REPLACE_ORG"

    workspaces {
      name = "azure-provenance-poc-b"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.hub_subscription_id
}
