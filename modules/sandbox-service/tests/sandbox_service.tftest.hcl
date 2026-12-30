mock_provider "azurerm" {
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

variables {
  deployment_name                  = "demo_dp"
  version_tag                      = "v2.26.0"
  location                         = "eastus2"
  resource_group_name              = "demo"
  resource_group_id                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo"
  vnet_id                          = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main"
  vnet_name                        = "demo-main"
  nodes_subnet_cidr                = "10.175.12.0/22"
  data_plane_subnet_cidrs          = ["10.175.0.0/21"]
  private_endpoint_subnet_id       = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main/subnets/pe"
  private_endpoint_subnet_cidr     = "10.175.8.0/26"
  vault_private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  blob_private_dns_zone_id         = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
  loop_egress_gateway_ip           = "10.175.7.250"
  key_vault_id                     = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv"
  brainstore_license_key_secret_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/secrets/brainstore-license-key"
  loop_runtime_principal_id        = "00000000-0000-0000-0000-0000000000aa"
}

# Distinct principals and role IDs catch swapped assignments.
override_resource {
  target = azurerm_user_assigned_identity.installer
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/installer"
    principal_id = "00000000-0000-0000-0000-000000000011"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.dns
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/dns"
    principal_id = "00000000-0000-0000-0000-000000000012"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.kubelet
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/kubelet"
    principal_id = "00000000-0000-0000-0000-000000000013"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.checkpoints_cmk
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/checkpoints-cmk"
    principal_id = "00000000-0000-0000-0000-000000000014"
  }
}

override_resource {
  target = azurerm_role_definition.installer_pki
  values = {
    role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000002/providers/Microsoft.Authorization/roleDefinitions/00000000-0000-0000-0000-000000000021"
  }
}

override_resource {
  target = azurerm_role_definition.blob_data
  values = {
    role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000002/providers/Microsoft.Authorization/roleDefinitions/00000000-0000-0000-0000-000000000022"
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = length(azurerm_network_security_group.sandbox.security_rule) == length(distinct([for r in azurerm_network_security_group.sandbox.security_rule : r.name]))
    error_message = "Azure requires NSG rule names to be unique across both directions."
  }
  assert {
    condition = (
      azurerm_role_assignment.installer_pki.scope == azurerm_key_vault.pki.id &&
      azurerm_role_assignment.installer_pki.principal_id == azurerm_user_assigned_identity.installer.principal_id &&
      azurerm_role_assignment.installer_pki.role_definition_id == azurerm_role_definition.installer_pki.role_definition_resource_id &&
      length(one(azurerm_role_definition.installer_pki.permissions).actions) == 0 &&
      toset(one(azurerm_role_definition.installer_pki.permissions).data_actions) == toset([
        "Microsoft.KeyVault/vaults/secrets/getSecret/action",
        "Microsoft.KeyVault/vaults/secrets/setSecret/action",
      ])
    )
    error_message = "The installer can only get and set secrets in the sandbox PKI vault."
  }
  assert {
    condition = (
      azurerm_role_assignment.installer_license.principal_id == azurerm_user_assigned_identity.installer.principal_id &&
      azurerm_role_assignment.installer_license.role_definition_name == "Key Vault Secrets User" &&
      azurerm_role_assignment.installer_cluster.principal_id == azurerm_user_assigned_identity.installer.principal_id &&
      azurerm_role_assignment.installer_cluster.scope == azurerm_kubernetes_cluster.sandbox.id &&
      azurerm_role_assignment.installer_cluster.role_definition_name == "Azure Kubernetes Service RBAC Cluster Admin"
    )
    error_message = "The installer needs the application license and cluster RBAC on sandbox AKS."
  }
  assert {
    condition = (
      azurerm_role_assignment.kubelet_checkpoints.scope == azurerm_storage_container.checkpoints.id &&
      azurerm_role_assignment.kubelet_checkpoints.principal_id == azurerm_user_assigned_identity.kubelet.principal_id &&
      azurerm_role_assignment.kubelet_checkpoints.role_definition_id == output.blob_data_role_id &&
      output.blob_data_role_id == azurerm_role_definition.blob_data.role_definition_resource_id &&
      toset(one(azurerm_role_definition.blob_data.permissions).actions) == toset(["Microsoft.Storage/storageAccounts/blobServices/containers/read"]) &&
      toset(one(azurerm_role_definition.blob_data.permissions).data_actions) == toset([
        for verb in ["read", "write", "add/action", "delete"] : "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/${verb}"
      ])
    )
    error_message = "Allow blob operations on checkpoints without container management."
  }
  assert {
    condition = (
      azurerm_role_assignment.checkpoints_cmk.scope == azurerm_key_vault_key.checkpoints.resource_versionless_id &&
      azurerm_role_assignment.checkpoints_cmk.principal_id == azurerm_user_assigned_identity.checkpoints_cmk.principal_id &&
      azurerm_role_assignment.checkpoints_cmk.role_definition_name == "Key Vault Crypto Service Encryption User" &&
      azurerm_role_assignment.cluster_network.role_definition_name == "Network Contributor" &&
      azurerm_role_assignment.cluster_network.scope == azurerm_subnet.nodes.id &&
      azurerm_role_assignment.cluster_network.principal_id == azurerm_user_assigned_identity.cluster.principal_id &&
      azurerm_role_assignment.cluster_kubelet_operator.role_definition_name == "Managed Identity Operator" &&
      azurerm_role_assignment.cluster_kubelet_operator.scope == azurerm_user_assigned_identity.kubelet.id &&
      azurerm_role_assignment.cluster_kubelet_operator.principal_id == azurerm_user_assigned_identity.cluster.principal_id
    )
    error_message = "Keep checkpoint encryption on its key and sandbox AKS grants on the node subnet and kubelet identity."
  }
  assert {
    condition = (
      azurerm_federated_identity_credential.dns.subject == "system:serviceaccount:braintrust-sandbox:external-dns" &&
      azurerm_federated_identity_credential.dns.issuer == azurerm_kubernetes_cluster.sandbox.oidc_issuer_url &&
      azurerm_federated_identity_credential.dns.user_assigned_identity_id == azurerm_user_assigned_identity.dns.id &&
      azurerm_role_assignment.dns_zone.role_definition_name == "Private DNS Zone Contributor" &&
      azurerm_role_assignment.dns_zone.scope == azurerm_private_dns_zone.sandbox.id &&
      azurerm_role_assignment.dns_zone.principal_id == azurerm_user_assigned_identity.dns.principal_id &&
      azurerm_role_assignment.dns_zone_reader.principal_id == azurerm_user_assigned_identity.dns.principal_id &&
      azurerm_role_assignment.dns_zone_reader.scope == var.resource_group_id &&
      azurerm_role_assignment.dns_zone_reader.role_definition_id == azurerm_role_definition.dns_zone_reader.role_definition_resource_id &&
      toset(one(azurerm_role_definition.dns_zone_reader.permissions).actions) == toset(["Microsoft.Network/privateDnsZones/read"])
    )
    error_message = "external-dns discovers zones in the resource group and manages only its own zone."
  }
  assert {
    condition = alltrue([
      for name in [
        azurerm_role_definition.dns_zone_reader.name,
        azurerm_role_definition.blob_data.name,
        azurerm_role_definition.installer_pki.name,
      ] : endswith(name, "-${local.role_suffix}")
    ])
    error_message = "Custom role names are unique per tenant, so each one carries the resource group suffix."
  }
  assert {
    condition     = kubernetes_job_v1.install.spec[0].template[0].spec[0].node_selector["braintrust.io/workload"] == "sandbox-system" && kubernetes_job_v1.install.spec[0].template[0].spec[0].node_selector["kubernetes.io/arch"] == "amd64"
    error_message = "The installer Job runs on the amd64 system node."
  }
  assert {
    condition     = kubernetes_job_v1.install.spec[0].backoff_limit == 0 && !kubernetes_job_v1.install.spec[0].template[0].spec[0].automount_service_account_token && kubernetes_job_v1.install.wait_for_completion
    error_message = "The installer Job runs once, mounts no API token, and Terraform waits for it."
  }
  assert {
    condition     = kubernetes_job_v1.install.spec[0].template[0].metadata[0].labels["azure.workload.identity/use"] == "true" && kubernetes_service_account_v1.installer.metadata[0].annotations["azure.workload.identity/client-id"] == azurerm_user_assigned_identity.installer.client_id
    error_message = "The installer Job uses the installer identity through Workload Identity."
  }
  assert {
    condition = (
      azurerm_federated_identity_credential.installer.subject == "system:serviceaccount:braintrust-sandbox-installer:sandbox-installer" &&
      azurerm_federated_identity_credential.installer.issuer == azurerm_kubernetes_cluster.sandbox.oidc_issuer_url &&
      azurerm_federated_identity_credential.installer.user_assigned_identity_id == azurerm_user_assigned_identity.installer.id
    )
    error_message = "The installer identity trusts only the installer service account on the sandbox cluster."
  }
  assert {
    condition     = startswith(kubernetes_job_v1.install.spec[0].template[0].spec[0].container[0].image, "mcr.microsoft.com/azure-cli:") && strcontains(kubernetes_job_v1.install.spec[0].template[0].spec[0].container[0].image, "@sha256:")
    error_message = "The installer image is pinned by digest."
  }
  assert {
    condition     = local.installer_config.kubernetes.server == "https://kubernetes.default.svc" && local.installer_config.kubernetes.ca == "CA-PEM"
    error_message = "The installer reaches the API through the in-cluster Service with the cluster CA."
  }
  assert {
    condition     = kubernetes_config_map_v1.installer.data["installer.py"] == file("${path.module}/installer/installer.py")
    error_message = "The Job mounts the installer source."
  }
  assert {
    condition     = length(azurerm_role_assignment.terraform_cluster_admin) == 0
    error_message = "Caller cluster admin must be opt-in."
  }
  assert {
    condition     = output.kubernetes.host == "https://demo-dp-sandbox-abc.hcp.eastus2.azmk8s.io:443"
    error_message = "The module returns the API endpoint for the caller's kubernetes provider."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.sandbox.name == "demo-dp-sandbox"
    error_message = "Cluster names replace underscores."
  }
  assert {
    condition     = !azurerm_kubernetes_cluster.sandbox.private_cluster_enabled && azurerm_kubernetes_cluster.sandbox.local_account_disabled && azurerm_kubernetes_cluster.sandbox.azure_active_directory_role_based_access_control[0].azure_rbac_enabled
    error_message = "The API server accepts Entra ID tokens only: local accounts disabled, Azure RBAC on."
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
    condition     = local.installer_config.license_vault_name == "demo-kv" && local.installer_config.license_key_secret_name == "brainstore-license-key"
    error_message = "Installer config derives Key Vault and license names."
  }
  assert {
    condition = (
      local.installer_config.pki_vault_name != local.installer_config.license_vault_name &&
      output.pki_vault_name == local.installer_config.pki_vault_name &&
      !azurerm_key_vault.pki.public_network_access_enabled &&
      azurerm_storage_account.checkpoints.public_network_access == "Disabled" &&
      azurerm_private_endpoint.pki.private_service_connection[0].private_connection_resource_id == azurerm_key_vault.pki.id &&
      alltrue([for grant in azurerm_role_assignment.loop_runtime_client_tls : startswith(grant.scope, "${azurerm_key_vault.pki.id}/secrets/") && !startswith(grant.scope, var.key_vault_id)]) &&
      azurerm_role_assignment.installer_license.scope == var.brainstore_license_key_secret_id
    )
    error_message = "Keep TLS material in the private PKI vault and license access on the application secret."
  }
  assert {
    condition     = kubernetes_job_v1.install.spec[0].active_deadline_seconds > 2 * local.installer_config.helm_timeout_seconds
    error_message = "The installer needs time for both the Helm upgrade and rollback."
  }
  assert {
    condition = (
      toset([for grant in azurerm_role_assignment.loop_runtime_client_tls : grant.scope]) == toset([
        for suffix in ["client-cert", "client-key", "server-ca"] : "${azurerm_key_vault.pki.id}/secrets/demo-dp-sandbox-${suffix}"
      ]) &&
      alltrue([for grant in azurerm_role_assignment.loop_runtime_client_tls :
        grant.principal_id == var.loop_runtime_principal_id && grant.role_definition_name == "Key Vault Secrets User"
      ])
    )
    error_message = "Loop Runtime reads only the three client TLS secrets."
  }
  assert {
    condition = (
      azurerm_role_assignment.loop_runtime_client_tls["client_key"].scope == "${azurerm_key_vault.pki.id}/secrets/demo-dp-sandbox-client-key" &&
      output.client_tls_key_vault_secrets.client_key == "demo-dp-sandbox-client-key"
    )
    error_message = "Loop Runtime grants are scoped to the secrets the installer writes."
  }
  assert {
    condition     = length(azurerm_management_lock.checkpoints) == 1
    error_message = "Checkpoints are locked by default."
  }
  assert {
    condition     = one([for rule in azurerm_network_security_group.sandbox.security_rule : rule if rule.name == "AllowPrivateEndpoints"]).source_address_prefixes == toset(["10.175.12.0/22", "10.248.0.0/14"])
    error_message = "Only the cluster reaches the private endpoints."
  }
  assert {
    condition = alltrue([
      for rule in azurerm_network_security_group.sandbox.security_rule :
      length(coalesce(rule.source_application_security_group_ids, [])) == 0 && length(coalesce(rule.destination_application_security_group_ids, [])) == 0
    ])
    error_message = "AKS ignores node pool ASGs without a preview feature, so NSG rules must not depend on them."
  }
  assert {
    condition     = one([for rule in azurerm_network_security_group.sandbox.security_rule : rule if rule.name == "AllowLoopRuntimeToWorkers"]).destination_address_prefix == "10.175.12.0/22"
    error_message = "Loop Runtime reaches workers on the nodes subnet."
  }
  assert {
    condition     = one([for rule in azurerm_network_security_group.sandbox.security_rule : rule if rule.name == "AllowWorkersToLoopEgressGateway"]).destination_address_prefix == "10.175.7.250"
    error_message = "Workers reach only Loop's forward proxy in the data plane."
  }
}

run "kubernetes_version_is_pinned" {
  command = plan
  variables {
    kubernetes_version = "1.33"
  }
  assert {
    condition = (
      azurerm_kubernetes_cluster.sandbox.kubernetes_version == "1.33" &&
      azurerm_kubernetes_cluster.sandbox.default_node_pool[0].orchestrator_version == "1.33" &&
      azurerm_kubernetes_cluster_node_pool.workers.orchestrator_version == "1.33"
    )
    error_message = "The control plane, system node and worker pool must follow kubernetes_version."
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

run "authorized_api_ranges_and_operators" {
  command = plan
  variables {
    api_authorized_ip_ranges      = ["192.0.2.10/32"]
    grant_terraform_cluster_admin = true
    terraform_principal_id        = "00000000-0000-0000-0000-0000000000EE"
    operator_principal_ids        = ["00000000-0000-0000-0000-0000000000ff", "00000000-0000-0000-0000-0000000000FF"]
  }
  assert {
    condition     = azurerm_kubernetes_cluster.sandbox.api_server_access_profile[0].authorized_ip_ranges == toset(["192.0.2.10/32"])
    error_message = "Authorized ranges limit the API server."
  }
  assert {
    condition     = keys(azurerm_role_assignment.operators) == ["00000000-0000-0000-0000-0000000000ff"]
    error_message = "Operator IDs must be deduplicated case-insensitively."
  }
}

run "caller_grant_disabled" {
  command = plan
  variables {
    grant_terraform_cluster_admin = false
    operator_principal_ids        = ["00000000-0000-0000-0000-0000000000ee"]
  }
  assert {
    condition     = length(azurerm_role_assignment.terraform_cluster_admin) == 0 && length(azurerm_role_assignment.operators) == 1
    error_message = "Without the caller grant, an operator grant for the caller stays."
  }
}

run "rejects_pod_cidr_too_small_for_workers" {
  command = plan
  variables {
    pod_cidr         = "10.248.0.0/16"
    worker_max_count = 400
  }
  expect_failures = [azurerm_kubernetes_cluster_node_pool.workers]
}

run "rejects_nodes_subnet_too_small_for_workers" {
  command = plan
  variables {
    nodes_subnet_cidr = "10.175.12.0/24"
    worker_max_count  = 400
  }
  expect_failures = [azurerm_kubernetes_cluster_node_pool.workers]
}

run "reject_wrong_installer_cluster" {
  command = plan
  override_data {
    target = data.kubernetes_config_map_v1.cluster_ca
    values = { data = { "ca.crt" = "APPLICATION-CLUSTER" } }
  }
  expect_failures = [data.kubernetes_config_map_v1.cluster_ca]
}

run "drain_retains_checkpoints" {
  command = apply
  variables {
    drain = true
  }
  assert {
    condition = (
      strcontains(kubernetes_job_v1.install.spec[0].template[0].spec[0].container[0].command[2], "installer.py delete") &&
      length(azurerm_management_lock.checkpoints) == 1 &&
      output.checkpoint_store == run.defaults.checkpoint_store
    )
    error_message = "Run the drain and uninstall path without deleting checkpoint storage or its lock."
  }
}


run "another_runner_keeps_ci_admin" {
  command = plan
  variables {
    grant_terraform_cluster_admin = true
    terraform_principal_id        = "00000000-0000-0000-0000-0000000000EE"
    operator_principal_ids        = ["00000000-0000-0000-0000-0000000000ff"]
  }
  override_data {
    target = data.azurerm_client_config.current
    values = {
      object_id       = "00000000-0000-0000-0000-000000000099"
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      subscription_id = "00000000-0000-0000-0000-000000000002"
    }
  }
  assert {
    condition = (
      lower(azurerm_role_assignment.terraform_cluster_admin[0].principal_id) == "00000000-0000-0000-0000-0000000000ee" &&
      keys(azurerm_role_assignment.operators) == ["00000000-0000-0000-0000-0000000000ff"]
    )
    error_message = "Changing the signed-in runner must not reassign CI admin or change the configured operators."
  }
}

run "admin_grant_requires_pinned_principal" {
  command = plan
  variables { grant_terraform_cluster_admin = true }
  expect_failures = [var.terraform_principal_id]
}

run "computed_admin_can_plan" {
  command = plan
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  module {
    source = "./tests/fixtures/computed-admin"
  }
}

run "reject_duplicate_admin_operator" {
  command = plan
  variables {
    grant_terraform_cluster_admin = true
    terraform_principal_id        = "00000000-0000-0000-0000-0000000000EE"
    operator_principal_ids        = ["00000000-0000-0000-0000-0000000000ee"]
  }
  expect_failures = [var.operator_principal_ids]
}

run "computed_admin_can_apply" {
  command = apply
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  module {
    source = "./tests/fixtures/computed-admin"
  }
}

run "customer_license_before_rotation" {
  command = apply
  variables {
    brainstore_license_key_secret_id = "${var.key_vault_id}/secrets/customer-license"
    license_key_revision             = "v1"
  }
  assert {
    condition = (
      azurerm_role_assignment.installer_license.scope == "${var.key_vault_id}/secrets/customer-license" &&
      local.installer_config.license_vault_name == "demo-kv" &&
      local.installer_config.license_key_secret_name == "customer-license"
    )
    error_message = "Custom license names must drive the installer read and its exact secret-scoped grant."
  }
}

run "customer_license_after_rotation" {
  command = apply
  variables {
    brainstore_license_key_secret_id = "${var.key_vault_id}/secrets/customer-license"
    license_key_revision             = "v2"
  }
  assert {
    condition     = output.installer_revision != run.customer_license_before_rotation.installer_revision
    error_message = "A non-secret license revision must rerun the installer even when its secret name stays unchanged."
  }
}
