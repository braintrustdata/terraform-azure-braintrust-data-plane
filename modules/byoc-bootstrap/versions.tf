terraform {
  required_version = ">= 1.17.2, < 1.18.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.16.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = "= 2.14.0"
    }
  }
}
