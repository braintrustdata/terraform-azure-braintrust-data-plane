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
  name        = "${local.cluster_name}-private-dns-zone-reader"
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

# Workers read and write filesystem checkpoints as the node identity; that is
# the identity's only data access.
resource "azurerm_role_assignment" "kubelet_checkpoints" {
  scope                = azurerm_storage_container.checkpoints.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.kubelet.principal_id
  principal_type       = "ServicePrincipal"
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
