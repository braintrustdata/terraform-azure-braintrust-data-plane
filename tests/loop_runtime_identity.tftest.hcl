mock_provider "azurerm" {
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/mock"
      principal_id = "00000000-0000-0000-0000-000000000001"
      client_id    = "00000000-0000-0000-0000-000000000002"
    }
  }
  mock_resource "azurerm_key_vault_key" {
    defaults = { id = "https://demo-kv.vault.azure.net/keys/demo/00000000000000000000000000000001" }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net" }
  }
  mock_resource "azurerm_storage_account" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Storage/storageAccounts/demostore"
    }
  }
}
mock_provider "random" {}
mock_provider "kubernetes" {}
mock_provider "http" {}
mock_provider "azapi" {}
mock_provider "time" {}

variables {
  location                    = "eastus2"
  braintrust_org_name         = "demo"
  brainstore_license_key      = "synthetic"
  sandbox_service_version_tag = "v2.27.0"
  create_aks_cluster          = true
}

override_module {
  target = module.main_vnet[0]
  outputs = {
    vnet_id                    = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo"
    private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo/subnets/endpoint"
    services_subnet_cidr       = "10.175.0.0/21"
    vnet_address_space         = "10.175.0.0/20"
  }
}
override_module {
  target = module.kms[0]
  outputs = {
    key_vault_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv"
  }
}
override_module {
  target  = module.k8s[0]
  outputs = { oidc_issuer_url = "https://oidc.example/" }
}
override_module {
  target = module.sandbox_service[0]
  outputs = {
    blob_data_role_id            = "/subscriptions/00000000-0000-0000-0000-000000000002/providers/Microsoft.Authorization/roleDefinitions/00000000-0000-0000-0000-000000000003"
    client_tls_key_vault_secrets = { client_cert = "cert", client_key = "key", server_ca = "ca" }
  }
}
override_module {
  target = module.database
}
override_module {
  target = module.redis
}

override_resource {
  target = module.storage.azurerm_storage_container.brainstore[0]
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Storage/storageAccounts/demostore/blobServices/default/containers/brainstore" }
}
override_resource {
  target = module.storage.azurerm_storage_container.code_bundles[0]
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Storage/storageAccounts/demostore/blobServices/default/containers/code-bundles" }
}

run "default_enabled_runtime" {
  command = apply

  assert {
    condition     = length(module.sandbox_service) == 1 && output.loop_runtime_helm_values.loopRuntime.enabled
    error_message = "Omitting enable_loop_runtime must provision the sandbox and produce enabled runtime Helm values."
  }

  assert {
    condition = (
      length(azurerm_role_assignment.loop_runtime_storage) == 2 &&
      toset([for grant in azurerm_role_assignment.loop_runtime_storage : grant.scope]) == toset([
        for name in ["brainstore", "code-bundles"] : "${module.storage.storage_account_id}/blobServices/default/containers/${name}"
      ]) &&
      alltrue([for grant in azurerm_role_assignment.loop_runtime_storage :
        grant.principal_id == azurerm_user_assigned_identity.loop_runtime[0].principal_id &&
        grant.role_definition_id == module.sandbox_service[0].blob_data_role_id
      ])
    )
    error_message = "Grant Loop blob access only on brainstore and code-bundles."
  }
  assert {
    condition = (
      azurerm_federated_identity_credential.loop_runtime[0].issuer == module.k8s[0].oidc_issuer_url &&
      azurerm_federated_identity_credential.loop_runtime[0].subject == "system:serviceaccount:braintrust:braintrust-loop-runtime" &&
      azurerm_federated_identity_credential.loop_runtime[0].user_assigned_identity_id == azurerm_user_assigned_identity.loop_runtime[0].id &&
      output.sandbox_service.loop_runtime_principal_id == azurerm_user_assigned_identity.loop_runtime[0].principal_id
    )
    error_message = "Loop must federate to its own service account on the application cluster."
  }
  assert {
    condition     = output.loop_runtime_helm_values.loopRuntime.image.tag == var.sandbox_service_version_tag
    error_message = "The overlay must run Loop Runtime from the Sandbox Service release."
  }
}

run "external_containers" {
  command = apply
  variables { create_storage_container = false }
  assert {
    condition     = length(azurerm_role_assignment.loop_runtime_storage) == 0 && output.sandbox_service.loop_runtime_principal_id != null
    error_message = "Expose the principal for caller-managed containers without falling back to account access."
  }
}

run "external_identity" {
  command = apply
  variables {
    sandbox_loop_runtime_principal_id = "00000000-0000-0000-0000-000000000004"
    sandbox_loop_runtime_client_id    = "00000000-0000-0000-0000-000000000005"
  }
  assert {
    condition = (
      length(azurerm_role_assignment.loop_runtime_storage) == 0 &&
      length(azurerm_federated_identity_credential.loop_runtime) == 0 &&
      output.sandbox_service.loop_runtime_principal_id == var.sandbox_loop_runtime_principal_id
    )
    error_message = "The caller controls federation and storage for an existing identity."
  }
}

run "disabled" {
  command = apply
  variables {
    enable_loop_runtime         = false
    sandbox_service_version_tag = null
  }
  assert {
    condition = (
      length(module.sandbox_service) == 0 &&
      length(azurerm_role_assignment.loop_runtime_storage) == 0 &&
      length(azurerm_user_assigned_identity.loop_runtime) == 0 &&
      length(azurerm_federated_identity_credential.loop_runtime) == 0 &&
      output.loop_runtime_helm_values == null &&
      output.sandbox_service == null
    )
    error_message = "Loop must create no identity or storage grants when disabled."
  }
}

run "draining_runtime" {
  command = apply
  variables { sandbox_service_drain = true }
  assert {
    condition     = length(module.sandbox_service) == 1 && !output.loop_runtime_helm_values.loopRuntime.enabled
    error_message = "Draining must disable the application runtime while preserving sandbox infrastructure."
  }
}

run "default_enabled_requires_release" {
  command = plan
  variables { sandbox_service_version_tag = null }
  expect_failures = [var.sandbox_service_version_tag]
}

run "admin_grant_requires_pinned_principal" {
  command = plan
  variables { sandbox_service_grant_terraform_cluster_admin = true }
  expect_failures = [var.sandbox_service_terraform_principal_id]
}

run "reject_duplicate_admin_operator" {
  command = plan
  variables {
    sandbox_service_grant_terraform_cluster_admin = true
    sandbox_service_terraform_principal_id        = "00000000-0000-0000-0000-0000000000EE"
    sandbox_service_operator_principal_ids        = ["00000000-0000-0000-0000-0000000000ee"]
  }
  expect_failures = [var.sandbox_service_operator_principal_ids]
}

run "explicit_external_identity" {
  command = apply
  variables {
    create_loop_runtime_identity      = false
    sandbox_loop_runtime_principal_id = "00000000-0000-0000-0000-000000000004"
    sandbox_loop_runtime_client_id    = "00000000-0000-0000-0000-000000000005"
  }
  assert {
    condition = (
      length(azurerm_user_assigned_identity.loop_runtime) == 0 &&
      length(azurerm_federated_identity_credential.loop_runtime) == 0 &&
      length(azurerm_role_assignment.loop_runtime_storage) == 0 &&
      output.sandbox_service.loop_runtime_principal_id == var.sandbox_loop_runtime_principal_id &&
      output.loop_runtime_helm_values.loopRuntime.serviceAccount.azureClientId == var.sandbox_loop_runtime_client_id
    )
    error_message = "External identity mode must use the supplied IDs without managing identity, federation or blob grants."
  }
}

run "external_identity_requires_principal" {
  command = plan
  variables { create_loop_runtime_identity = false }
  expect_failures = [var.sandbox_loop_runtime_principal_id]
}

run "external_identity_requires_client_id" {
  command = plan
  variables {
    create_loop_runtime_identity      = false
    sandbox_loop_runtime_principal_id = "00000000-0000-0000-0000-000000000004"
  }
  expect_failures = [var.sandbox_loop_runtime_client_id]
}

run "reject_external_identity_in_creation_mode" {
  command = plan
  variables {
    create_loop_runtime_identity      = true
    sandbox_loop_runtime_principal_id = "00000000-0000-0000-0000-000000000004"
    sandbox_loop_runtime_client_id    = "00000000-0000-0000-0000-000000000005"
  }
  expect_failures = [var.sandbox_loop_runtime_principal_id]
}

run "reject_creation_mode_on_external_cluster" {
  command = plan
  variables {
    create_aks_cluster                = false
    create_loop_runtime_identity      = true
    sandbox_loop_runtime_principal_id = "00000000-0000-0000-0000-000000000004"
    sandbox_loop_runtime_client_id    = "00000000-0000-0000-0000-000000000005"
  }
  expect_failures = [var.create_loop_runtime_identity]
}

run "application_admin_grant_requires_pinned_principal" {
  command = plan
  variables { grant_terraform_key_vault_administrator = true }
  expect_failures = [var.terraform_key_vault_administrator_principal_id]
}

run "explicit_creation_mode" {
  command = apply
  variables { create_loop_runtime_identity = true }
  assert {
    condition = (
      length(azurerm_user_assigned_identity.loop_runtime) == 1 &&
      length(azurerm_federated_identity_credential.loop_runtime) == 1 &&
      output.loop_runtime_helm_values.loopRuntime.serviceAccount.azureClientId == azurerm_user_assigned_identity.loop_runtime[0].client_id
    )
    error_message = "Explicit creation mode must keep the module-managed identity and federation path."
  }
}

run "external_application_cluster" {
  command = apply
  variables {
    create_aks_cluster                = false
    create_loop_runtime_identity      = false
    sandbox_loop_runtime_principal_id = "00000000-0000-0000-0000-000000000004"
    sandbox_loop_runtime_client_id    = "00000000-0000-0000-0000-000000000005"
  }
  assert {
    condition = (
      length(module.k8s) == 0 &&
      length(azurerm_user_assigned_identity.loop_runtime) == 0 &&
      output.sandbox_service.loop_runtime_principal_id == var.sandbox_loop_runtime_principal_id
    )
    error_message = "An external application cluster must use the supplied runtime identity."
  }
}

run "reject_network_controls_for_existing_vault" {
  command = plan
  variables {
    key_vault_id             = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/external"
    enable_loop_runtime      = false
    key_vault_network_access = { network_acls = {} }
  }
  expect_failures = [var.key_vault_network_access]
}

run "custom_runtime_subject_and_handoff" {
  command = apply
  variables {
    workload_identity = { namespace = "custom-ns", service_accounts = { api = "custom-api", brainstore = "custom-store", loop_runtime = "custom-loop" } }
  }
  assert {
    condition = (
      azurerm_federated_identity_credential.loop_runtime[0].subject == "system:serviceaccount:custom-ns:custom-loop" &&
      output.loop_runtime_helm_values.loopRuntime.serviceAccount.name == "custom-loop" &&
      output.workload_identity_configuration.namespace == "custom-ns"
    )
    error_message = "Loop federation and the Helm account name must match the effective configuration."
  }
}

run "custom_external_runtime_identity" {
  command = apply
  variables {
    create_loop_runtime_identity      = false
    sandbox_loop_runtime_principal_id = "00000000-0000-0000-0000-000000000004"
    sandbox_loop_runtime_client_id    = "00000000-0000-0000-0000-000000000005"
    workload_identity                 = { namespace = "custom-ns", service_accounts = { loop_runtime = "external-loop" } }
  }
  assert {
    condition = (
      length(azurerm_federated_identity_credential.loop_runtime) == 0 &&
      output.loop_runtime_helm_values.loopRuntime.serviceAccount.name == "external-loop" &&
      output.loop_runtime_helm_values.loopRuntime.serviceAccount.azureClientId == var.sandbox_loop_runtime_client_id
    )
    error_message = "Custom names must not create federation for a caller-managed identity."
  }
}

run "custom_names_without_loop" {
  command = plan
  variables {
    enable_loop_runtime = false
    workload_identity   = { namespace = "custom-ns" }
  }
  assert {
    condition     = output.loop_runtime_helm_values == null && output.workload_identity_configuration.namespace == "custom-ns"
    error_message = "Custom application names must also work with Loop disabled."
  }
}

run "reject_shared_service_account_names" {
  command = plan
  variables { workload_identity = { service_accounts = { api = "shared", loop_runtime = "shared" } } }
  expect_failures = [var.workload_identity]
}

run "reject_invalid_service_account_name" {
  command = plan
  variables { workload_identity = { service_accounts = { api = "invalid_account" } } }
  expect_failures = [var.workload_identity]
}

run "external_vault_handoff" {
  command = apply
  variables {
    enable_loop_runtime = false
    key_vault_id        = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/external-app"
  }
  assert {
    condition     = output.application_key_vault.id == var.key_vault_id && output.application_key_vault.name == "external-app"
    error_message = "Caller-provided vaults must expose their real name without modifying vault networking."
  }
}

run "customer_owned_license" {
  command = apply
  variables {
    key_vault_id                                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/customer-app"
    brainstore_license_key                      = null
    existing_brainstore_license_key_secret_name = "customer-license"
    brainstore_license_key_revision             = "v1"
    sandbox_vault_private_dns_zone_id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  }
  assert {
    condition = (
      length(azurerm_key_vault_secret.brainstore_license_key) == 0 &&
      length(module.kms) == 0 &&
      output.application_key_vault.secret_names.brainstore_license_key == "customer-license" &&
      output.brainstore_license.secret_resource_id == "${var.key_vault_id}/secrets/customer-license" &&
      output.brainstore_license.customer_managed && output.brainstore_license.revision == "v1"
    )
    error_message = "An external license must not create a secret or vault and must reach the application and installer through the same reference."
  }
}

run "managed_license_keeps_defaults" {
  command = apply
  assert {
    condition = (
      length(azurerm_key_vault_secret.brainstore_license_key) == 1 &&
      azurerm_key_vault_secret.brainstore_license_key[0].name == "brainstore-license-key" &&
      output.application_key_vault.secret_names.brainstore_license_key == "brainstore-license-key" &&
      !output.brainstore_license.customer_managed
    )
    error_message = "The original inline license path must retain its secret name and managed ownership."
  }
}

run "reject_missing_license" {
  command = plan
  variables { brainstore_license_key = null }
  expect_failures = [var.brainstore_license_key]
}

run "reject_empty_license_with_loop" {
  command = plan
  variables { brainstore_license_key = "  " }
  expect_failures = [var.brainstore_license_key]
}

run "drain_does_not_require_an_inline_license_value" {
  command = plan
  variables {
    brainstore_license_key = ""
    sandbox_service_drain  = true
  }
  assert {
    condition     = length(azurerm_key_vault_secret.brainstore_license_key) == 1
    error_message = "Draining an existing empty-then-populated installation must preserve the managed secret."
  }
}

run "legacy_empty_license_without_loop" {
  command = plan
  variables {
    brainstore_license_key = ""
    enable_loop_runtime    = false
  }
  assert {
    condition     = length(azurerm_key_vault_secret.brainstore_license_key) == 1
    error_message = "Keep the existing two-step license population option for installations without Loop."
  }
}

run "reject_two_license_owners" {
  command = plan
  variables {
    key_vault_id                                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/customer-app"
    existing_brainstore_license_key_secret_name = "customer-license"
    enable_loop_runtime                         = false
  }
  expect_failures = [var.brainstore_license_key]
}

run "reject_external_license_without_existing_vault" {
  command = plan
  variables {
    brainstore_license_key                      = null
    existing_brainstore_license_key_secret_name = "customer-license"
  }
  expect_failures = [var.existing_brainstore_license_key_secret_name]
}

run "reject_invalid_external_license_name" {
  command = plan
  variables {
    key_vault_id                                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/customer-app"
    brainstore_license_key                      = null
    existing_brainstore_license_key_secret_name = "license/version"
    enable_loop_runtime                         = false
  }
  expect_failures = [var.existing_brainstore_license_key_secret_name]
}

run "reject_license_name_owned_by_another_resource" {
  command = plan
  variables {
    key_vault_id                                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/customer-app"
    brainstore_license_key                      = null
    existing_brainstore_license_key_secret_name = "FUNCTION-SECRET-KEY"
    enable_loop_runtime                         = false
  }
  expect_failures = [var.existing_brainstore_license_key_secret_name]
}
