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
  location                    = "eastus2"
  braintrust_org_name         = "demo"
  brainstore_license_key      = "synthetic"
  create_aks_cluster          = true
  sandbox_service_version_tag = "v2.27.0"

  create_loop_runtime_identity      = false
  sandbox_loop_runtime_principal_id = azurerm_user_assigned_identity.runtime.principal_id
  sandbox_loop_runtime_client_id    = azurerm_user_assigned_identity.runtime.client_id

  grant_terraform_key_vault_administrator        = true
  terraform_key_vault_administrator_principal_id = azurerm_user_assigned_identity.ci.principal_id
}
