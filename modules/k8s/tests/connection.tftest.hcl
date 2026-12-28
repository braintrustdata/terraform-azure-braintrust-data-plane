mock_provider "azapi" {}

# All resources and identities are synthetic; no Azure credentials are used.
mock_provider "azurerm" {
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = {
      id              = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test/providers/Microsoft.ContainerService/managedClusters/identity-test"
      oidc_issuer_url = "https://oidc.example.invalid/"

    }
  }
}

variables {
  deployment_name     = "identity-test"
  resource_group_name = "identity-test"
  resource_group_id   = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test"
  location            = "eastus2"
  services_subnet_id  = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test/providers/Microsoft.Network/virtualNetworks/test/subnets/services"
  key_vault_id        = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test/providers/Microsoft.KeyVault/vaults/test"
  storage_account_id  = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test/providers/Microsoft.Storage/storageAccounts/test"
}

override_resource {
  target = azurerm_user_assigned_identity.aks_identity
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/platform"
    principal_id = "00000000-0000-0000-0000-000000000101"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.braintrust_service_account
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/workload"
    principal_id = "00000000-0000-0000-0000-000000000102"
  }
}

run "unavailable_connection_is_null" {
  command = apply
  assert {
    condition     = output.kubernetes == null
    error_message = "Missing connection fields must not break infrastructure planning."
  }
}
