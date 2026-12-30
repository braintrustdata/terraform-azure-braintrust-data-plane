mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main" }
  }

  mock_resource "azurerm_key_vault" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-pki"
    }
  }
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      subscription_id = "00000000-0000-0000-0000-000000000002"
      object_id       = "00000000-0000-0000-0000-0000000000ee"
    }
  }
  mock_resource "azurerm_storage_account" {
    defaults = {
      id                    = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Storage/storageAccounts/btsbxtest"
      primary_blob_endpoint = "https://btsbxtest.blob.core.windows.net/"
    }
  }
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = {
      id              = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ContainerService/managedClusters/demo-dp-sandbox"
      oidc_issuer_url = "https://oidc.example/"
      kube_config = [{
        host                   = "https://demo-dp-sandbox-abc.hcp.eastus2.azmk8s.io:443"
        cluster_ca_certificate = "Q0EtUEVN" # base64("CA-PEM")
      }]
    }
  }
  mock_resource "azurerm_key_vault_secret" {
    defaults = {
      resource_versionless_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/secrets/mock"
    }
  }
  mock_resource "azurerm_key_vault_key" {
    defaults = {
      id                      = "https://demo-kv.vault.azure.net/keys/mock/00000000000000000000000000000001"
      resource_versionless_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/keys/mock"
      versionless_id          = "https://demo-kv.vault.azure.net/keys/mock"
    }
  }
  mock_resource "azurerm_storage_container" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Storage/storageAccounts/btsbxtest/blobServices/default/containers/sandbox-filesystems"
    }
  }

  mock_resource "azurerm_private_endpoint" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateEndpoints/mock"
    }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/mock"
      principal_id = "00000000-0000-0000-0000-0000000000bb"
      client_id    = "00000000-0000-0000-0000-0000000000cc"
    }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/demo-dp.sandbox.internal"
    }
  }
  mock_resource "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main/subnets/mock"
    }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/networkSecurityGroups/mock"
    }
  }
  mock_resource "azurerm_application_security_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/applicationSecurityGroups/mock"
    }
  }
  mock_resource "azurerm_role_definition" {
    defaults = {
      role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000002/providers/Microsoft.Authorization/roleDefinitions/00000000-0000-0000-0000-0000000000dd"
    }
  }
}

mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/demo-dp.sandbox.internal/virtualNetworkLinks/mock"
    }
  }
}
mock_provider "random" {}
mock_provider "time" {}
mock_provider "kubernetes" {
  mock_data "kubernetes_config_map_v1" {
    defaults = { data = { "ca.crt" = "CA-PEM" } }
  }
}

mock_provider "http" {
  mock_data "http" {
    defaults = {
      status_code   = 200
      response_body = <<-YAML
        Outputs:
          SandboxServiceChartUrl:
            Value: https://braintrust-cf-us-east-1.s3.amazonaws.com/sandbox-service/a7357c8608ae8cc4fcce96af000393722aaa3d3633da569d6ff49f757d367c51/sandbox-service-0.1.0.tgz
          SandboxServiceHelmValues:
            Value:
              Fn::Sub:
                - '{"image": "public.ecr.aws/braintrust/sandbox-service:abc", "replicas": 1, "prewarmTemplates": [{"image": "public.ecr.aws/braintrust/codex-runtime@sha256:def", "resources": {"vcpu_count": $${LoopRuntimeSandboxVcpuCount}}}]}'
                - {}
      YAML
    }
  }
}


run "computed_external_identity_can_plan" {
  command = plan
  module { source = "./tests/fixtures/computed-runtime-identity" }
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
}

run "computed_external_identity_can_apply" {
  command = apply
  module { source = "./tests/fixtures/computed-runtime-identity" }
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  assert {
    condition = (
      module.braintrust.sandbox_service.loop_runtime_principal_id == azurerm_user_assigned_identity.runtime.principal_id &&
      module.braintrust.loop_runtime_helm_values.loopRuntime.serviceAccount.azureClientId == azurerm_user_assigned_identity.runtime.client_id
    )
    error_message = "The composed module must pass the computed external runtime identity through to the sandbox TLS grants and Helm values."
  }
}

override_module {
  target  = module.braintrust.module.database
  outputs = { postgres_connection_string_secret_name = "postgres-connection-string" }
}
override_module {
  target  = module.braintrust.module.redis
  outputs = { redis_connection_string_secret_name = "redis-connection-string" }
}
override_module {
  target = module.braintrust.module.k8s[0]
  outputs = {
    oidc_issuer_url             = "https://oidc.example/"
    workload_identity_client_id = "00000000-0000-0000-0000-000000000055"
    workload_placement = {
      services   = { "kubernetes.azure.com/agentpool" = "services" }
      brainstore = { "kubernetes.azure.com/agentpool" = "brainstore" }
    }
  }
}

run "application_handoff" {
  command = apply
  module { source = "./tests/fixtures/computed-runtime-identity" }
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  assert {
    condition = (
      output.application_contract.vault.name == "demo-kv" &&
      output.application_contract.vault.secret_names.postgres_connection_string == "postgres-connection-string" &&
      output.application_contract.vault.secret_names.redis_connection_string == "redis-connection-string" &&
      output.application_contract.vault.secret_names.function_key == "function-secret-key" &&
      output.application_contract.vault.secret_names.brainstore_license_key == "brainstore-license-key" &&
      output.application_contract.vault.secret_names.storage_connection_string == "azure-storage-connection-string" &&
      output.application_contract.storage.brainstoreContainer == "brainstore"
    )
    error_message = "The application handoff must expose actual resource references without credential values."
  }
}

override_resource {
  target = module.braintrust.module.kms[0].azurerm_key_vault.main
  values = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv" }
}

run "application_handoff_custom_names" {
  command = apply
  module { source = "./tests/fixtures/computed-runtime-identity" }
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  variables {
    workload_identity = { namespace = "custom-ns", service_accounts = { api = "custom-api", brainstore = "custom-store", loop_runtime = "custom-loop" } }
  }
  assert {
    condition = (
      output.application_contract.identity.namespace == "custom-ns" &&
      output.application_contract.loop.loopRuntime.serviceAccount.name == "custom-loop"
    )
    error_message = "Configured identities must survive the root module handoff."
  }
}

run "application_handoff_without_loop" {
  command = apply
  module { source = "./tests/fixtures/computed-runtime-identity" }
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  variables { enable_loop_runtime = false }
  assert {
    condition     = output.application_contract.loop == null && module.braintrust.sandbox_service == null
    error_message = "Opting out must omit both the sandbox and the Loop Helm overlay."
  }
}

run "application_handoff_external_license" {
  command = apply
  module { source = "./tests/fixtures/computed-runtime-identity" }
  variables {
    key_vault_id                                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/customer-app"
    existing_brainstore_license_key_secret_name = "customer-license"
  }
  assert {
    condition = (
      output.application_contract.vault.name == "customer-app" &&
      output.application_contract.vault.secret_names.brainstore_license_key == "customer-license" &&
      module.braintrust.brainstore_license.customer_managed
    )
    error_message = "Customer-owned license references must reach CSI without carrying a license value."
  }
}
