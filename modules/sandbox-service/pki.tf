# No application identity is granted access to this vault. The installer
# creates and maintains its secrets via the private endpoint. Terraform manages
# no secrets here, so the Terraform caller needs no vault data role.
resource "random_id" "pki" {
  byte_length = 8
}

resource "azurerm_key_vault" "pki" {
  name                          = "bt-pki-${random_id.pki.hex}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  public_network_access_enabled = false
  soft_delete_retention_days    = 7
  purge_protection_enabled      = true
  tags                          = local.common_tags
}

resource "azurerm_private_endpoint" "pki" {
  name                = "${local.cluster_name}-pki"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.private_endpoint_subnet_id
  tags                = local.common_tags

  private_service_connection {
    name                           = "${local.cluster_name}-pki"
    private_connection_resource_id = azurerm_key_vault.pki.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "pki"
    private_dns_zone_ids = [var.vault_private_dns_zone_id]
  }
}
