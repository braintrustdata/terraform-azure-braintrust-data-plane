# Workload identities replace the AWS EKS Pod Identity roles.
locals {
  oidc_issuer = azurerm_kubernetes_cluster.sandbox.oidc_issuer_url
}

# external-dns: manages worker records in the private zone.
resource "azurerm_user_assigned_identity" "dns" {
  name                = "${local.cluster_name}-external-dns"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_federated_identity_credential" "dns" {
  name                = "external-dns"
  resource_group_name = var.resource_group_name
  parent_id           = azurerm_user_assigned_identity.dns.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = local.oidc_issuer
  subject             = "system:serviceaccount:${local.namespace}:external-dns"
}

resource "azurerm_role_assignment" "dns_zone" {
  scope                = azurerm_private_dns_zone.sandbox.id
  role_definition_name = "Private DNS Zone Contributor"
  principal_id         = azurerm_user_assigned_identity.dns.principal_id
  principal_type       = "ServicePrincipal"
}

# external-dns lists zones in the resource group.
resource "azurerm_role_assignment" "dns_reader" {
  scope                = var.resource_group_id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.dns.principal_id
  principal_type       = "ServicePrincipal"
}

# sandbox-service workers: read/write filesystem checkpoints only.
resource "azurerm_user_assigned_identity" "filesystems" {
  name                = "${local.cluster_name}-filesystems"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_federated_identity_credential" "filesystems" {
  name                = "sandbox-service"
  resource_group_name = var.resource_group_name
  parent_id           = azurerm_user_assigned_identity.filesystems.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = local.oidc_issuer
  subject             = "system:serviceaccount:${local.namespace}:sandbox-service"
}

resource "azurerm_role_assignment" "filesystems" {
  scope                = azurerm_storage_container.checkpoints.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.filesystems.principal_id
  principal_type       = "ServicePrincipal"
}

# Loop Runtime: worker discovery only, the Azure RBAC equivalent of the AWS
# braintrust:sandbox-worker-node-readers Kubernetes group. No admin access.
resource "azurerm_role_definition" "worker_node_reader" {
  name        = "${local.cluster_name}-worker-node-reader"
  scope       = azurerm_kubernetes_cluster.sandbox.id
  description = "Read Sandbox Service worker nodes for Loop Runtime discovery."

  permissions {
    actions      = ["Microsoft.ContainerService/managedClusters/read"]
    data_actions = ["Microsoft.ContainerService/managedClusters/nodes/read"]
  }

  assignable_scopes = [azurerm_kubernetes_cluster.sandbox.id]
}

resource "azurerm_role_assignment" "loop_runtime_node_reader" {
  scope              = azurerm_kubernetes_cluster.sandbox.id
  role_definition_id = azurerm_role_definition.worker_node_reader.role_definition_resource_id
  principal_id       = var.loop_runtime_principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "operators" {
  for_each             = toset(var.operator_principal_ids)
  scope                = azurerm_kubernetes_cluster.sandbox.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = each.value
}
