# Both principal IDs stay unknown during planning under the mocked provider.
resource "azurerm_user_assigned_identity" "runtime" {
  name                = "external-loop-runtime"
  location            = "eastus2"
  resource_group_name = "demo"
}

resource "azurerm_user_assigned_identity" "ci" {
  name                = "ci-runner"
  location            = "eastus2"
  resource_group_name = "demo"
}

module "braintrust" {
  source = "../../.."
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  location                                    = "eastus2"
  braintrust_org_name                         = "demo"
  brainstore_license_key                      = var.existing_brainstore_license_key_secret_name == null ? "synthetic" : null
  existing_brainstore_license_key_secret_name = var.existing_brainstore_license_key_secret_name
  key_vault_id                                = var.key_vault_id
  sandbox_vault_private_dns_zone_id           = var.key_vault_id == null ? null : "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  workload_identity                           = var.workload_identity
  enable_loop_runtime                         = var.enable_loop_runtime
  create_aks_cluster                          = true
  sandbox_service_version_tag                 = "v2.27.0"

  create_loop_runtime_identity      = false
  sandbox_loop_runtime_principal_id = azurerm_user_assigned_identity.runtime.principal_id
  sandbox_loop_runtime_client_id    = azurerm_user_assigned_identity.runtime.client_id

  grant_terraform_key_vault_administrator        = true
  terraform_key_vault_administrator_principal_id = azurerm_user_assigned_identity.ci.principal_id
}

output "application_contract" {
  value = {
    identity              = module.braintrust.workload_identity_configuration
    application_client_id = module.braintrust.workload_identity_client_id
    tenant_id             = module.braintrust.azure_tenant_id
    vault                 = module.braintrust.application_key_vault
    storage               = module.braintrust.helm_object_storage_values
    placement             = module.braintrust.aks_workload_placement
    loop                  = module.braintrust.loop_runtime_helm_values
  }
}

variable "workload_identity" {
  description = "Forward the requested workload names through the composed test root."
  type        = any
  default     = {}
}

variable "enable_loop_runtime" {
  type    = bool
  default = true
}

variable "key_vault_id" {
  type    = string
  default = null
}

variable "existing_brainstore_license_key_secret_name" {
  type    = string
  default = null
}
