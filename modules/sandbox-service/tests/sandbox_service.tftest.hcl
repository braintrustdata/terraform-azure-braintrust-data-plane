mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      subscription_id = "00000000-0000-0000-0000-000000000002"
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
    }
  }
  mock_resource "azurerm_key_vault_secret" {
    defaults = {
      resource_versionless_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/secrets/mock"
    }
  }
  mock_resource "azurerm_key_vault_key" {
    defaults = {
      resource_versionless_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/keys/mock"
      versionless_id          = "https://demo-kv.vault.azure.net/keys/mock"
    }
  }
  mock_resource "azurerm_storage_container" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Storage/storageAccounts/btsbxtest/blobServices/default/containers/sandbox-filesystems"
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
  mock_resource "azurerm_nat_gateway" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/natGateways/mock"
    }
  }
  mock_resource "azurerm_public_ip" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/publicIPAddresses/mock"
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
      id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/secrets/mock"
    }
  }
}
mock_provider "random" {}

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

variables {
  deployment_name                  = "demo_dp"
  version_tag                      = "v2.26.0"
  location                         = "eastus2"
  resource_group_name              = "demo"
  resource_group_id                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo"
  vnet_id                          = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main"
  vnet_name                        = "demo-main"
  nodes_subnet_cidr                = "10.175.12.0/22"
  installer_subnet_cidr            = "10.175.9.0/27"
  data_plane_subnet_cidrs          = ["10.175.0.0/21"]
  private_endpoint_subnet_id       = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main/subnets/pe"
  private_endpoint_subnet_cidr     = "10.175.8.0/26"
  blob_private_dns_zone_id         = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
  loop_egress_gateway_ip           = "10.175.7.250"
  key_vault_id                     = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv"
  brainstore_license_key_secret_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/secrets/brainstore-license-key"
  loop_runtime_principal_id        = "00000000-0000-0000-0000-0000000000aa"
}

run "defaults" {
  command = apply

  assert {
    condition     = length(azurerm_network_security_group.sandbox.security_rule) == length(distinct([for r in azurerm_network_security_group.sandbox.security_rule : r.name]))
    error_message = "Azure requires NSG rule names to be unique across both directions."
  }
  assert {
    condition     = alltrue([for secret in azapi_resource.tls : secret.type == "Microsoft.KeyVault/vaults/secrets@2023-07-01"])
    error_message = "TLS secrets must be created through ARM, which never returns their values to Terraform state."
  }
  assert {
    condition     = azapi_resource.install.body.properties.storageAccountSettings.storageAccountKey != ""
    error_message = "Deployment scripts need the installer storage account key."
  }
  assert {
    condition     = azurerm_subnet_nat_gateway_association.installer.subnet_id == azurerm_subnet.installer.id
    error_message = "The installer subnet needs the NAT gateway for outbound access."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.sandbox.name == "demo-dp-sandbox"
    error_message = "Cluster names replace underscores."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.sandbox.private_cluster_enabled && azurerm_kubernetes_cluster.sandbox.local_account_disabled
    error_message = "The cluster must be private with local accounts disabled."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.sandbox.node_os_upgrade_channel == "None"
    error_message = "Node image upgrades would reimage workers running sandboxes."
  }
  assert {
    condition     = azurerm_kubernetes_cluster_node_pool.workers.vm_size == "Standard_D16ds_v6"
    error_message = "Workers default to a local NVMe size."
  }
  assert {
    condition     = azurerm_kubernetes_cluster_node_pool.workers.node_taints == tolist(["braintrust.io/sandbox=true:NoSchedule"]) && azurerm_kubernetes_cluster_node_pool.workers.node_labels["braintrust.io/workload"] == "sandbox-service"
    error_message = "Workers carry the chart's label and taint."
  }
  assert {
    condition     = local.checkpoint_store == "https://btsbxtest.blob.core.windows.net/sandbox-filesystems/sandbox-filesystems"
    error_message = "Checkpoint store must be an Azure Blob URL the worker's object_store parses."
  }
  assert {
    condition     = local.helm_values.externalDns.provider == "azure-private-dns" && !local.helm_values.nodeAutoscaler.enabled && local.helm_values.workerNodeReaderGroup == ""
    error_message = "Helm values must use Azure DNS and AKS's own autoscaler."
  }
  assert {
    condition     = local.helm_values.image == "public.ecr.aws/braintrust/sandbox-service:abc" && local.helm_values.prewarmTemplates[0].image == "public.ecr.aws/braintrust/codex-runtime@sha256:def"
    error_message = "Images come from the release metadata."
  }
  assert {
    condition     = local.installer_config.key_vault_name == "demo-kv" && local.installer_config.license_key_secret_name == "brainstore-license-key"
    error_message = "Installer config derives Key Vault and license names."
  }
  assert {
    condition     = length(azurerm_role_assignment.loop_runtime_client_tls) == 3 && !contains(keys(azurerm_role_assignment.loop_runtime_client_tls), "server")
    error_message = "Loop Runtime reads only the three client TLS secrets."
  }
  assert {
    condition     = azapi_resource.install.body.properties.azCliVersion == "2.67.0" && azapi_resource.install.body.properties.timeout == "PT1H"
    error_message = "Installer deployment script settings."
  }
  assert {
    condition     = length(azurerm_management_lock.checkpoints) == 1
    error_message = "Checkpoints are locked by default."
  }
  assert {
    condition     = one([for rule in azurerm_network_security_group.sandbox.security_rule : rule if rule.name == "AllowKubernetesApi"]).source_address_prefixes == toset(["10.175.12.0/22", "10.248.0.0/14", "10.175.9.0/27"])
    error_message = "Only the cluster and installer may reach the Kubernetes API."
  }
  assert {
    condition     = one([for rule in azurerm_network_security_group.sandbox.security_rule : rule if rule.name == "AllowWorkersToLoopEgressGateway"]).destination_address_prefix == "10.175.7.250"
    error_message = "Workers reach only Loop's forward proxy in the data plane."
  }
}

run "unlocked_checkpoints" {
  command = plan
  variables {
    checkpoint_delete_lock = false
  }
  assert {
    condition     = length(azurerm_management_lock.checkpoints) == 0
    error_message = "The lock can be removed before disabling the service."
  }
}

run "rejects_worker_sizes_without_local_nvme" {
  command = plan
  variables {
    worker_vm_size = "Standard_D16ds_v5"
  }
  expect_failures = [var.worker_vm_size]
}

run "rejects_small_installer_subnet" {
  command = plan
  variables {
    installer_subnet_cidr = "10.175.9.0/28"
  }
  expect_failures = [var.installer_subnet_cidr]
}

run "rejects_pod_cidr_too_small_for_workers" {
  command = plan
  variables {
    pod_cidr         = "10.248.0.0/16"
    worker_max_count = 400
  }
  expect_failures = [azurerm_kubernetes_cluster_node_pool.workers]
}
