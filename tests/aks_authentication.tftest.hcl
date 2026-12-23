mock_provider "azurerm" {}
mock_provider "random" {}
mock_provider "azapi" {}
mock_provider "http" {}
mock_provider "kubernetes" {}
mock_provider "time" {}

variables {
  braintrust_org_name    = "auth-test"
  brainstore_license_key = "test-only"
  location               = "eastus2"
  enable_loop_runtime    = false
}

override_module {
  target = module.kms[0]
  outputs = {
    key_vault_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.KeyVault/vaults/test"
  }
}

override_module {
  target = module.main_vnet[0]
  outputs = {
    vnet_id                    = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test"
    services_subnet_id         = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/services"
    private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test/subnets/endpoints"
  }
}

override_module {
  target = module.database
}

override_module {
  target = module.redis
}

override_module {
  target = module.storage
  outputs = {
    storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.Storage/storageAccounts/test"
  }
}

override_module {
  target = module.k8s[0]
  outputs = {
    cluster_id  = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.ContainerService/managedClusters/test"
    kube_config = "test-only-kubeconfig"
  }
}

run "externally_managed_cluster_has_no_id" {
  command = plan

  assert {
    condition = (
      length(module.sandbox_service) == 0 &&
      length(azurerm_user_assigned_identity.loop_runtime) == 0 &&
      length(azurerm_federated_identity_credential.loop_runtime) == 0 &&
      length(azurerm_role_assignment.loop_runtime_storage) == 0 &&
      output.loop_runtime_helm_values == null &&
      output.aks_kubernetes == null && output.aks_workload_placement == null && output.aks_oidc_issuer_url == null
    )
    error_message = "Explicitly disabling Loop must leave its infrastructure, identities and Helm values disabled."
  }
  assert {
    condition     = output.aks_cluster_id == null
    error_message = "The module must not report an AKS resource ID when it does not create the cluster."
  }
}

run "created_cluster_id_is_exposed" {
  command = plan
  variables {
    create_aks_cluster = true
    aks_authentication = {}
  }
  assert {
    condition     = output.aks_cluster_id == "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/test/providers/Microsoft.ContainerService/managedClusters/test"
    error_message = "The public module must expose the module-created AKS resource ID."
  }
}

run "authentication_requires_module_created_cluster" {
  command = plan
  variables {
    aks_authentication = {}
  }
  expect_failures = [var.aks_authentication]
}
