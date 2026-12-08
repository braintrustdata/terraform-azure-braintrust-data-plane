# Dedicated private storage for filesystem checkpoints, like the AWS
# deployment-owned checkpoint bucket. Workers receive access to this container
# only; no API or Brainstore storage permissions.
resource "random_string" "checkpoints" {
  length  = 10
  lower   = true
  upper   = false
  numeric = true
  special = false
}

resource "azurerm_storage_account" "checkpoints" {
  name                            = "btsbx${random_string.checkpoints.result}"
  resource_group_name             = var.resource_group_name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "ZRS"
  account_kind                    = "StorageV2"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  shared_access_key_enabled       = false
  public_network_access_enabled   = false
  allow_nested_items_to_be_public = false
  # TODO: add a customer-managed key, matching modules/storage.
  # TODO: decide on deletion safety. AWS keeps no force-delete on its bucket,
  # so a nonempty bucket blocks disabling the fleet.

  tags = local.common_tags
}

resource "azurerm_storage_container" "checkpoints" {
  name                  = "sandbox-filesystems"
  storage_account_id    = azurerm_storage_account.checkpoints.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "checkpoints" {
  storage_account_id = azurerm_storage_account.checkpoints.id

  rule {
    name    = "expire-checkpoints"
    enabled = true
    filters {
      blob_types = ["blockBlob"]
      # TODO: exclude shared base-image chunks once their prefix is known; on
      # AWS they do not expire.
      prefix_match = ["${azurerm_storage_container.checkpoints.name}/"]
    }
    actions {
      base_blob {
        delete_after_days_since_creation_greater_than = var.checkpoint_retention_days
      }
    }
  }
}

resource "azurerm_private_endpoint" "checkpoints" {
  name                = "${azurerm_storage_account.checkpoints.name}-endpoint"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = local.common_tags

  private_service_connection {
    name                           = "${azurerm_storage_account.checkpoints.name}-connection"
    private_connection_resource_id = azurerm_storage_account.checkpoints.id
    is_manual_connection           = false
    subresource_names              = ["blob"]
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.blob_private_dns_zone_id]
  }
}
