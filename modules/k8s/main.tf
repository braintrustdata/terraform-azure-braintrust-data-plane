locals {
  cluster_name             = "${var.deployment_name}-${var.cluster_name}"
  authentication_tenant_id = var.authentication == null ? null : lower(coalesce(var.authentication.tenant_id, data.azurerm_client_config.current[0].tenant_id))
  tags = merge(
    {
      BraintrustDeploymentName = var.deployment_name
    },
    var.custom_tags
  )
}

data "azurerm_client_config" "current" {
  count = var.authentication == null ? 0 : 1
}

resource "azurerm_user_assigned_identity" "aks_identity" {
  resource_group_name = var.resource_group_name
  location            = var.location
  name                = "${local.cluster_name}-identity"
  tags                = local.tags
}

# Keep resource-group management on the control-plane identity. Application
# secrets and storage use the separate workload identity below.
resource "azurerm_role_assignment" "aks_identity" {
  for_each = toset([
    "Contributor",
  ])
  scope                = var.resource_group_id
  role_definition_name = each.value
  principal_id         = azurerm_user_assigned_identity.aks_identity.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_kubernetes_cluster" "aks" {
  location            = var.location
  resource_group_name = var.resource_group_name
  name                = local.cluster_name
  identity {
    type = "UserAssigned"
    identity_ids = [
      azurerm_user_assigned_identity.aks_identity.id,
    ]
  }

  role_based_access_control_enabled = true
  local_account_disabled            = var.authentication == null ? false : var.authentication.local_account_disabled

  dynamic "azure_active_directory_role_based_access_control" {
    for_each = var.authentication[*]
    content {
      tenant_id              = local.authentication_tenant_id
      azure_rbac_enabled     = azure_active_directory_role_based_access_control.value.azure_rbac_enabled
      admin_group_object_ids = sort(distinct([for id in azure_active_directory_role_based_access_control.value.admin_group_object_ids : lower(id)]))
    }
  }

  sku_tier = "Standard"
  tags     = local.tags
  default_node_pool {
    name                 = "nodepool"
    vm_size              = var.system_pool_vm_size
    node_count           = 3
    min_count            = 3
    max_count            = 6
    auto_scaling_enabled = true
    vnet_subnet_id       = var.services_subnet_id
    upgrade_settings {
      drain_timeout_in_minutes      = 0
      max_surge                     = "10%"
      node_soak_duration_in_minutes = 0
    }
  }

  key_vault_secrets_provider {
    secret_rotation_enabled = true
  }

  oidc_issuer_enabled = true

  dns_prefix = local.cluster_name
  # private_cluster_enabled             = false
  # private_cluster_public_fqdn_enabled = false
  # private_dns_zone_id                 = azurerm_private_dns_zone.aks.id
  workload_identity_enabled = true

  # Retain Terraform-managed node pools when using the AzureRM 5 schema.
  node_provisioning_profile {
    mode = "Manual"
  }

  storage_profile {
    blob_driver_enabled         = true
    disk_driver_enabled         = false
    file_driver_enabled         = false
    snapshot_controller_enabled = false
  }

  monitor_metrics {
    annotations_allowed = null
    labels_allowed      = "nodes=[*]"
  }

  # Establish the control plane's management grant before provisioning AKS.
  depends_on = [azurerm_role_assignment.aks_identity]

  lifecycle {
    ignore_changes = [
      default_node_pool[0].node_count,
      # AzureRM can read the Gateway API settings in gateway.tf as a
      # web_app_routing block. Removing that block would also clear them.
      web_app_routing
    ]

    precondition {
      condition = var.authentication == null ? true : (
        !var.authentication.azure_rbac_enabled ||
        local.authentication_tenant_id == lower(data.azurerm_client_config.current[0].tenant_id)
      )
      error_message = "Azure RBAC for Kubernetes authorization requires the authentication tenant to match the AKS subscription tenant."
    }
  }
}

# This extension enables ephemeral local disks on the nodes.
# They will be configured with RAID0 automatically if there are multiple disks.
resource "azurerm_kubernetes_cluster_extension" "container_storage" {
  name           = "acstor"
  cluster_id     = azurerm_kubernetes_cluster.aks.id
  extension_type = "microsoft.azurecontainerstoragev2"

  # AKS rejects overlapping node-pool and extension operations. Finish both
  # user pools before installing the extension; destroy it before the pools.
  depends_on = [
    azurerm_kubernetes_cluster_node_pool.brainstore,
    azurerm_kubernetes_cluster_node_pool.services,
  ]
}

resource "azurerm_kubernetes_cluster_node_pool" "brainstore" {
  kubernetes_cluster_id = azurerm_kubernetes_cluster.aks.id
  auto_scaling_enabled  = true
  # Using ephemeral prevents the first temp disk from being used for a large RAID0 volume for brainstore. Use Managed instead.
  os_disk_type                = "Managed"
  kubelet_disk_type           = "OS"
  name                        = "brainstore"
  mode                        = "User"
  min_count                   = var.brainstore_pool_min_count
  max_count                   = var.brainstore_pool_max_count
  node_count                  = var.brainstore_pool_min_count
  vm_size                     = var.brainstore_pool_vm_size
  vnet_subnet_id              = var.services_subnet_id
  temporary_name_for_rotation = "bstorerotate"
  tags                        = local.tags
  upgrade_settings {
    drain_timeout_in_minutes      = 0
    max_surge                     = "10%"
    node_soak_duration_in_minutes = 0
  }
  lifecycle {
    ignore_changes = [
      node_count
    ]
  }
}

resource "azurerm_kubernetes_cluster_node_pool" "services" {
  kubernetes_cluster_id       = azurerm_kubernetes_cluster.aks.id
  auto_scaling_enabled        = true
  os_disk_type                = "Managed"
  kubelet_disk_type           = "OS"
  name                        = "services"
  mode                        = "User"
  min_count                   = var.services_pool_min_count
  max_count                   = var.services_pool_max_count
  node_count                  = var.services_pool_min_count
  vm_size                     = var.services_pool_vm_size
  vnet_subnet_id              = var.services_subnet_id
  temporary_name_for_rotation = "svcsrotate"
  tags                        = local.tags
  upgrade_settings {
    drain_timeout_in_minutes      = 0
    max_surge                     = "10%"
    node_soak_duration_in_minutes = 0
  }
  lifecycle {
    ignore_changes = [
      node_count
    ]
  }
}

#----------------------------------------------------------------------------------------------
# Braintrust Workload Identity
#----------------------------------------------------------------------------------------------
# Separate managed identity for Braintrust workloads with specific permissions
# This identity is used by the Braintrust pods to access Azure resources like Key Vault and Storage

resource "azurerm_user_assigned_identity" "braintrust_service_account" {
  name                = "${local.cluster_name}-braintrust-sa"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.tags
}

resource "azurerm_role_assignment" "braintrust_key_vault" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.braintrust_service_account.principal_id
}

resource "azurerm_role_assignment" "braintrust_storage" {
  scope                = var.storage_account_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.braintrust_service_account.principal_id
}

#----------------------------------------------------------------------------------------------
# Federated identity credentials
#----------------------------------------------------------------------------------------------
# Format: `system:serviceaccount:<kubernetes-namespace>:<kubernetes-service-account-name>`
# These are hard coded to match the default service account name in the helm chart.
# What does this do in English:
# When a Kubernetes service account with this specific identity
# tries to authenticate, trust it and grant it access to the Azure resources associated with this
# user-assigned managed identity.

resource "azurerm_federated_identity_credential" "braintrust_api" {
  name                      = "${local.cluster_name}-braintrust-api"
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  user_assigned_identity_id = azurerm_user_assigned_identity.braintrust_service_account.id
  subject                   = "system:serviceaccount:${var.workload_identity.namespace}:${var.workload_identity.service_accounts.api}"
}

resource "azurerm_federated_identity_credential" "brainstore" {
  name                      = "${local.cluster_name}-brainstore"
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  user_assigned_identity_id = azurerm_user_assigned_identity.braintrust_service_account.id
  subject                   = "system:serviceaccount:${var.workload_identity.namespace}:${var.workload_identity.service_accounts.brainstore}"
}

# Uncommenting these plus the private_* ones in the k8s cluster above makes the cluster private.
# Meaning there is no way to run kubectl from outside of the VNet (e.g. your laptop).
# If there is demand we can parameterize this.
# resource "azurerm_private_dns_zone" "aks" {
#   resource_group_name = var.resource_group_name
#   name                = "privatelink.${var.location}.azmk8s.io"
# }

# resource "azurerm_private_dns_zone_virtual_network_link" "aksdns_in_aksvnet" {
#   name                  = "aksvnet-akszone"
#   resource_group_name   = var.resource_group_name
#   private_dns_zone_name = azurerm_private_dns_zone.aks.name
#   virtual_network_id    = data.azurerm_virtual_network.main.id
#   registration_enabled  = false
# }
