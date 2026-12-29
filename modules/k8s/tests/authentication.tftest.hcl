mock_provider "azapi" {}

# All providers are mocked. These plans require no Azure credentials or resources.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      subscription_id = "00000000-0000-0000-0000-000000000001"
    }
  }
}

variables {
  deployment_name     = "auth-test"
  resource_group_name = "auth-test"
  resource_group_id   = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/auth-test"
  location            = "eastus2"
  services_subnet_id  = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/auth-test/providers/Microsoft.Network/virtualNetworks/test/subnets/services"
  key_vault_id        = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/auth-test/providers/Microsoft.KeyVault/vaults/test"
  storage_account_id  = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/auth-test/providers/Microsoft.Storage/storageAccounts/test"
}

run "legacy_authentication_is_unchanged" {
  command = plan

  assert {
    condition = (
      length(azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control) == 0 &&
      !azurerm_kubernetes_cluster.aks.local_account_disabled &&
      azurerm_kubernetes_cluster.aks.role_based_access_control_enabled
    )
    error_message = "Omitting authentication must retain local accounts and Kubernetes RBAC without adding managed Entra."
  }
}

run "managed_entra_defaults" {
  command = plan
  variables {
    authentication = {}
  }

  assert {
    condition = (
      azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control[0].azure_rbac_enabled &&
      azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control[0].tenant_id == "00000000-0000-0000-0000-000000000001" &&
      length(azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control[0].admin_group_object_ids) == 0 &&
      azurerm_kubernetes_cluster.aks.local_account_disabled
    )
    error_message = "Opting in must use the subscription tenant, Azure RBAC, disabled local accounts, and no automatic administrator group."
  }
}

run "customer_administrator_groups" {
  command = plan
  variables {
    authentication = {
      tenant_id = "00000000-0000-0000-0000-000000000001"
      admin_group_object_ids = [
        "00000000-0000-0000-0000-00000000000A",
        "00000000-0000-0000-0000-00000000000a",
        "00000000-0000-0000-0000-000000000002",
      ]
    }
  }
  assert {
    condition = (
      length(azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control[0].admin_group_object_ids) == 2 &&
      toset(azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control[0].admin_group_object_ids) == toset([
        "00000000-0000-0000-0000-000000000002",
        "00000000-0000-0000-0000-00000000000a",
      ])
    )
    error_message = "Each supplied administrator group should be configured once, regardless of UUID casing."
  }
}

run "native_kubernetes_rbac" {
  command = plan
  variables {
    authentication = {
      azure_rbac_enabled     = false
      admin_group_object_ids = ["00000000-0000-0000-0000-000000000002"]
    }
  }
  assert {
    condition = (
      !azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control[0].azure_rbac_enabled &&
      azurerm_kubernetes_cluster.aks.local_account_disabled
    )
    error_message = "Native Kubernetes RBAC must retain Entra sign-in and the configured local-account restriction."
  }
}

run "local_accounts_can_be_retained_explicitly" {
  command = plan
  variables {
    authentication = {
      local_account_disabled = false
    }
  }
  assert {
    condition = (
      length(azurerm_kubernetes_cluster.aks.azure_active_directory_role_based_access_control) == 1 &&
      !azurerm_kubernetes_cluster.aks.local_account_disabled
    )
    error_message = "Customers must be able to retain local accounts explicitly while enabling Entra."
  }
}

run "azure_rbac_rejects_another_tenant" {
  command = plan
  variables {
    authentication = {
      tenant_id = "00000000-0000-0000-0000-000000000099"
    }
  }
  expect_failures = [azurerm_kubernetes_cluster.aks]
}

run "invalid_tenant_is_rejected" {
  command = plan
  variables {
    authentication = {
      tenant_id = "not-a-tenant-id"
    }
  }
  expect_failures = [var.authentication]
}

run "invalid_group_is_rejected" {
  command = plan
  variables {
    authentication = {
      admin_group_object_ids = ["group-display-name"]
    }
  }
  expect_failures = [var.authentication]
}
