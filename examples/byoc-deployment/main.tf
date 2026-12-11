terraform {
  required_version = ">= 1.17.2, < 1.18.0"
  backend "azurerm" {}
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "= 4.81.0" }
    random  = { source = "hashicorp/random", version = "= 3.9.1" }
    azapi   = { source = "azure/azapi", version = "= 2.14.0" }
    http    = { source = "hashicorp/http", version = "= 3.6.3" }
  }
}

variable "bootstrap_output_file" {
  description = "Protected, non-secret JSON from terraform output -json in the separate bootstrap."
  type        = string
}
variable "workload_key" {
  description = "Stable data-plane ID enrolled by the regional bootstrap."
  type        = string
}
variable "deployment_name" { type = string }
variable "braintrust_org_name" { type = string }
variable "brainstore_license_key" {
  type      = string
  sensitive = true
}
variable "vnet_address_space_cidr" { type = string }
variable "create_sandbox_service" {
  type    = bool
  default = false
}
variable "sandbox_service_version_tag" {
  type    = string
  default = null
}
variable "sandbox_nodes_subnet_cidr" {
  type    = string
  default = null
}
variable "sandbox_installer_subnet_cidr" {
  type    = string
  default = null
}

locals {
  bootstrap = jsondecode(file(var.bootstrap_output_file))
  identity  = local.bootstrap.deployment_identity.value
  workload  = local.bootstrap.workloads.value[var.workload_key]
}

provider "azurerm" {
  subscription_id                 = local.workload.state_backend.subscription_id
  tenant_id                       = local.identity.tenant_id
  client_id                       = local.identity.client_id
  resource_provider_registrations = "none"
  storage_use_azuread             = true
  features {
    key_vault {
      purge_soft_delete_on_destroy          = false
      purge_soft_deleted_keys_on_destroy    = false
      purge_soft_deleted_secrets_on_destroy = false
    }
  }
}

data "azurerm_client_config" "current" {}
resource "terraform_data" "deployment_caller" {
  lifecycle {
    precondition {
      condition     = lower(data.azurerm_client_config.current.object_id) == lower(local.identity.principal_id)
      error_message = "Run the data-plane lifecycle as the enrolled Deployment identity."
    }
  }
}

# Small functional configuration. Customer production sizing needs a separate
# capacity review. The Azure Loop dependency remains unmerged/unqualified.
module "braintrust" {
  source                       = "../.."
  deployment_name              = var.deployment_name
  location                     = local.workload.location
  existing_resource_group_name = local.workload.resource_group_name
  braintrust_org_name          = var.braintrust_org_name
  brainstore_license_key       = var.brainstore_license_key
  vnet_address_space_cidr      = var.vnet_address_space_cidr
  create_aks_cluster           = true
  aks_authentication = {
    azure_rbac_enabled     = true
    local_account_disabled = true
  }
  aks_system_pool_vm_size               = "Standard_D2s_v5"
  aks_brainstore_pool_vm_size           = "Standard_D8ds_v6"
  aks_brainstore_pool_min_count         = 1
  aks_brainstore_pool_max_count         = 2
  aks_services_pool_vm_size             = "Standard_D2s_v5"
  aks_services_pool_min_count           = 1
  aks_services_pool_max_count           = 2
  postgres_sku_name                     = "MO_Standard_E2ds_v5"
  postgres_storage_mb                   = 32768
  postgres_storage_tier                 = "P4"
  redis_sku_name                        = "Standard"
  redis_family                          = "C"
  redis_capacity                        = 1
  enable_front_door                     = false
  create_sandbox_service                = var.create_sandbox_service
  sandbox_service_version_tag           = var.sandbox_service_version_tag
  sandbox_service_nodes_subnet_cidr     = var.sandbox_nodes_subnet_cidr
  sandbox_service_installer_subnet_cidr = var.sandbox_installer_subnet_cidr
  depends_on                            = [terraform_data.deployment_caller]
}

output "aks_cluster_id" { value = module.braintrust.aks_cluster_id }
output "aks_cluster_name" { value = module.braintrust.aks_cluster_name }
output "loop_runtime_helm_values" { value = module.braintrust.loop_runtime_helm_values }
output "helm_handoff" {
  description = "Non-secret infrastructure inputs for the separate Helm release."
  value = {
    tenant_id                   = module.braintrust.azure_tenant_id
    workload_identity_client_id = module.braintrust.workload_identity_client_id
    key_vault_name              = module.braintrust.key_vault_name
    object_storage              = module.braintrust.helm_object_storage_values
  }
}
