mock_provider "azapi" {}

# All resources and identities are synthetic; no Azure credentials are used.
mock_provider "azurerm" {
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = {
      id              = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/identity-test/providers/Microsoft.ContainerService/managedClusters/identity-test"
      oidc_issuer_url = "https://oidc.example.invalid/"
      kube_config = [{
        host                   = "https://aks.example.invalid"
        cluster_ca_certificate = "Q0EtUEVN"
      }]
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

run "platform_management_and_application_data_access_are_separate" {
  command = apply

  assert {
    condition     = toset(keys(azurerm_role_assignment.aks_identity)) == toset(["Contributor"])
    error_message = "The platform identity must receive only the intentional Contributor management grant, without Kubernetes administrator or Key Vault data grants."
  }

  assert {
    condition = (
      toset(azurerm_kubernetes_cluster.aks.identity[0].identity_ids) == toset([azurerm_user_assigned_identity.aks_identity.id]) &&
      azurerm_role_assignment.aks_identity["Contributor"].role_definition_name == "Contributor" &&
      azurerm_role_assignment.aks_identity["Contributor"].scope == var.resource_group_id &&
      azurerm_role_assignment.aks_identity["Contributor"].principal_id == azurerm_user_assigned_identity.aks_identity.principal_id
    )
    error_message = "Platform management access must remain on the cluster identity at the deployment resource group."
  }

  assert {
    condition = (
      azurerm_user_assigned_identity.aks_identity.principal_id != azurerm_user_assigned_identity.braintrust_service_account.principal_id &&
      azurerm_federated_identity_credential.braintrust_api.user_assigned_identity_id == azurerm_user_assigned_identity.braintrust_service_account.id &&
      azurerm_federated_identity_credential.brainstore.user_assigned_identity_id == azurerm_user_assigned_identity.braintrust_service_account.id
    )
    error_message = "API and Brainstore must federate to the application identity and remain separate from the AKS control plane."
  }

  assert {
    condition = (
      azurerm_role_assignment.braintrust_key_vault.role_definition_name == "Key Vault Secrets User" &&
      azurerm_role_assignment.braintrust_key_vault.scope == var.key_vault_id &&
      azurerm_role_assignment.braintrust_key_vault.principal_id == azurerm_user_assigned_identity.braintrust_service_account.principal_id
    )
    error_message = "Application secrets must remain assigned to the separate workload identity at the intended vault."
  }

  assert {
    condition = (
      azurerm_role_assignment.braintrust_storage.role_definition_name == "Storage Blob Data Contributor" &&
      azurerm_role_assignment.braintrust_storage.scope == var.storage_account_id &&
      azurerm_role_assignment.braintrust_storage.principal_id == azurerm_user_assigned_identity.braintrust_service_account.principal_id
    )
    error_message = "Application storage access must remain assigned to the workload identity at the intended storage account."
  }
}

run "custom_federation_subjects" {
  command = plan
  variables {
    workload_identity = { namespace = "custom-ns", service_accounts = { api = "custom-api", brainstore = "custom-store" } }
  }
  assert {
    condition = (
      azurerm_federated_identity_credential.braintrust_api.subject == "system:serviceaccount:custom-ns:custom-api" &&
      azurerm_federated_identity_credential.brainstore.subject == "system:serviceaccount:custom-ns:custom-store" &&
      azurerm_federated_identity_credential.braintrust_api.user_assigned_identity_id == azurerm_user_assigned_identity.braintrust_service_account.id
    )
    error_message = "Custom subjects must retain the workload identity and grant boundaries."
  }
}

run "reject_invalid_namespace" {
  command = plan
  variables { workload_identity = { namespace = "Invalid_Namespace" } }
  expect_failures = [var.workload_identity]
}

run "provider_connection_contains_no_credentials" {
  command = apply
  assert {
    condition = (
      toset(keys(output.kubernetes)) == toset(["host", "cluster_ca_certificate"]) &&
      output.kubernetes.host == "https://aks.example.invalid" &&
      output.workload_placement.services["kubernetes.azure.com/agentpool"] == azurerm_kubernetes_cluster_node_pool.services.name &&
      output.workload_placement.brainstore["kubernetes.azure.com/agentpool"] == azurerm_kubernetes_cluster_node_pool.brainstore.name
    )
    error_message = "Provider connection fields must exclude static credentials and selectors must match actual pools."
  }
}
