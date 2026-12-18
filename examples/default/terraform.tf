terraform {
  # Store terraform state locally. Only use this for local testing.
  backend "local" {
    path = "terraform.tfstate"
  }

  # Example storing terraform state in Azure Blob Storage.
  # backend "azurerm" {
  #     resource_group_name  = "<your-resource-group-name>"
  #     storage_account_name = "<your-storage-account-name>"
  #     container_name       = "<your-container-name>"
  #     key                  = "braintrust.tfstate"
  # }

  required_version = ">= 1.10.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.15.0, < 6.0.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = ">= 2.0.0, < 3.0.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.31, < 4.0"
    }
  }
}
