# external-dns manages worker records in the private zone through Workload
# Identity. The installer's post-renderer adds the pod label, service-account
# annotation and azure.json the published chart does not carry.
resource "azurerm_user_assigned_identity" "dns" {
  name                = "${local.cluster_name}-external-dns"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_federated_identity_credential" "dns" {
  name = "external-dns"

  user_assigned_identity_id = azurerm_user_assigned_identity.dns.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.sandbox.oidc_issuer_url
  subject                   = "system:serviceaccount:${local.namespace}:external-dns"
}

resource "azurerm_role_assignment" "dns_zone" {
  scope                = azurerm_private_dns_zone.sandbox.id
  role_definition_name = "Private DNS Zone Contributor"
  principal_id         = azurerm_user_assigned_identity.dns.principal_id
  principal_type       = "ServicePrincipal"
}

# external-dns lists the resource group's private zones to find its own; this
# role allows that listing and nothing else.
resource "azurerm_role_definition" "dns_zone_reader" {
  name        = "${local.cluster_name}-private-dns-zone-reader-${local.role_suffix}"
  scope       = var.resource_group_id
  description = "List private DNS zones for the Sandbox Service external-dns."

  permissions {
    actions = ["Microsoft.Network/privateDnsZones/read"]
  }

  assignable_scopes = [var.resource_group_id]
}

resource "azurerm_role_assignment" "dns_zone_reader" {
  scope              = var.resource_group_id
  role_definition_id = azurerm_role_definition.dns_zone_reader.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.dns.principal_id
  principal_type     = "ServicePrincipal"
}

# Custom role names must be unique across the tenant.
locals {
  role_suffix = substr(sha256(lower(var.resource_group_id)), 0, 10)
}

# Use the same object permissions on separate containers. The built-in
# Storage Blob Data Contributor can also delete the container itself.
resource "azurerm_role_definition" "blob_data" {
  name              = "${local.cluster_name}-blob-data-${local.role_suffix}"
  scope             = var.resource_group_id
  assignable_scopes = [var.resource_group_id]
  description       = "Read container properties and manage blobs for Loop."

  permissions {
    actions = ["Microsoft.Storage/storageAccounts/blobServices/containers/read"]
    data_actions = [
      "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/read",
      "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/write",
      "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/add/action",
      "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/delete",
    ]
  }
}

# All sandbox pools share the kubelet identity. Its only storage grant is
# on the dedicated checkpoint container.
resource "azurerm_role_assignment" "kubelet_checkpoints" {
  scope              = azurerm_storage_container.checkpoints.id
  role_definition_id = azurerm_role_definition.blob_data.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.kubelet.principal_id
  principal_type     = "ServicePrincipal"
}

# The Terraform caller's own grant is in bootstrap.tf; a second assignment of
# the same role to the same principal would fail.
resource "azurerm_role_assignment" "operators" {
  for_each = toset([
    for id in var.operator_principal_ids : lower(id)
    if !(var.grant_terraform_cluster_admin && lower(id) == lower(data.azurerm_client_config.current.object_id))
  ])
  scope                = azurerm_kubernetes_cluster.sandbox.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = each.value
}
