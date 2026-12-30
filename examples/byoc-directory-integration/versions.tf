terraform {
  required_version = ">= 1.17.2, < 1.18.0"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "= 3.10.0"
    }
    msgraph = {
      source  = "microsoft/msgraph"
      version = "= 0.6.0"
    }
  }
}

# Both providers use the same customer-managed directory installer.
provider "azuread" {
  tenant_id = var.customer_tenant_id
  client_id = var.installer_client_id
  use_cli   = false
}

provider "msgraph" {
  tenant_id = var.customer_tenant_id
  client_id = var.installer_client_id
  use_cli   = false
}
