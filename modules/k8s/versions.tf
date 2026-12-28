terraform {
  required_version = ">= 1.10.0"
  required_providers {
    azapi = {
      source  = "azure/azapi"
      version = ">= 2.14.0, < 3.0.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.15.0, < 6.0.0"
    }
  }
}
