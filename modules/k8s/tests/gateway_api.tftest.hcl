mock_provider "azurerm" {
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.ContainerService/managedClusters/test" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/test"
      principal_id = "00000000-0000-0000-0000-000000000001"
      client_id    = "00000000-0000-0000-0000-000000000002"
    }
  }
}
mock_provider "azapi" {}

variables {
  deployment_name     = "gateway-test"
  resource_group_name = "test"
  resource_group_id   = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test"
  location            = "eastus2"
  services_subnet_id  = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/services"
  key_vault_id        = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.KeyVault/vaults/test"
  storage_account_id  = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Storage/storageAccounts/test"
}

run "legacy_cluster_has_no_gateway_patch" {
  command = plan
  assert {
    condition     = length(azapi_update_resource.gateway_api) == 0 && output.gateway_api == null
    error_message = "Omitting the feature must leave managed ingress untouched."
  }
}

run "enable_gateway" {
  command = apply
  variables { gateway_api_enabled = true }
  assert {
    condition = (
      azapi_update_resource.gateway_api[0].body.properties.ingressProfile.gatewayAPI.installation == "Standard" &&
      azapi_update_resource.gateway_api[0].body.properties.ingressProfile.webAppRouting.gatewayAPIImplementations.appRoutingIstio.mode == "Enabled" &&
      azapi_update_resource.gateway_api[0].resource_id == output.cluster_id &&
      output.gateway_api.enabled && output.gateway_api.gateway_class_name == "approuting-istio"
    )
    error_message = "Enablement must target the application cluster and expose its managed GatewayClass."
  }
}

# Same mocked state as enable_gateway. Disabling updates the ARM settings
# instead of merely removing the update resource from state.
run "disable_controller_on_retained_cluster" {
  command = apply
  variables { gateway_api_enabled = false }
  assert {
    condition = (
      length(azapi_update_resource.gateway_api) == 1 &&
      azapi_update_resource.gateway_api[0].body.properties.ingressProfile.webAppRouting.gatewayAPIImplementations.appRoutingIstio.mode == "Disabled" &&
      azapi_update_resource.gateway_api[0].body.properties.ingressProfile.gatewayAPI.installation == "Standard" &&
      !output.gateway_api.enabled && output.cluster_id == run.enable_gateway.cluster_id
    )
    error_message = "Disablement must send Disabled on the existing cluster and retain the managed CRDs."
  }
}

run "reenable_same_cluster" {
  command = apply
  variables { gateway_api_enabled = true }
  assert {
    condition     = output.cluster_id == run.enable_gateway.cluster_id && output.gateway_api.enabled
    error_message = "Re-enabling must retain the cluster identity."
  }
}
