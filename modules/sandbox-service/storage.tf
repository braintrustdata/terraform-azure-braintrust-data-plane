# Dedicated private storage for filesystem checkpoints, like the AWS
# deployment-owned checkpoint bucket. Only the worker nodes' identity can use
# it; workers get no API or Brainstore storage permissions.
resource "random_string" "storage_suffix" {
  length  = 10
  lower   = true
  upper   = false
  numeric = true
  special = false
}

resource "azurerm_user_assigned_identity" "checkpoints_cmk" {
  name                = "${local.cluster_name}-checkpoints-cmk"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_key_vault_key" "checkpoints" {
  name         = "${local.name_prefix}-sandbox-checkpoints-key"
  key_vault_id = var.key_vault_id
  key_type     = "RSA"
  key_size     = 4096
  key_opts     = ["decrypt", "encrypt", "sign", "unwrapKey", "verify", "wrapKey"]
  tags         = local.common_tags
}

resource "azurerm_role_assignment" "checkpoints_cmk" {
  scope                = azurerm_key_vault_key.checkpoints.resource_versionless_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.checkpoints_cmk.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_storage_account" "checkpoints" {
  name                            = "btsbx${random_string.storage_suffix.result}"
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
  default_to_oauth_authentication = true

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.checkpoints_cmk.id]
  }

  customer_managed_key {
    key_vault_key_id          = azurerm_key_vault_key.checkpoints.versionless_id
    user_assigned_identity_id = azurerm_user_assigned_identity.checkpoints_cmk.id
  }

  tags = local.common_tags

  depends_on = [azurerm_role_assignment.checkpoints_cmk]
}

# Terraform creates the container through the management plane, so the
# runner needs no data-plane access to this private account.
resource "azurerm_storage_container" "checkpoints" {
  name                  = "sandbox-filesystems"
  storage_account_id    = azurerm_storage_account.checkpoints.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "checkpoints" {
  storage_account_id = azurerm_storage_account.checkpoints.id

  # Same scope as AWS: checkpoints expire, shared base-image chunks do not.
  rule {
    name    = "expire-checkpoints"
    enabled = true
    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["${azurerm_storage_container.checkpoints.name}/sandbox-filesystems/sandbox-checkpoints-v1/"]
    }
    actions {
      base_blob {
        delete_after_days_since_creation_greater_than = var.checkpoint_retention_days
      }
    }
  }
}

# AWS blocks deleting the checkpoint bucket while it holds data. Here a delete
# lock keeps checkpoints until an operator sets checkpoint_delete_lock = false
# and applies, before disabling the service.
resource "azurerm_management_lock" "checkpoints" {
  count      = var.checkpoint_delete_lock ? 1 : 0
  name       = "${local.cluster_name}-checkpoints"
  scope      = azurerm_storage_account.checkpoints.id
  lock_level = "CanNotDelete"
  notes      = "Sandbox filesystem checkpoints. Set checkpoint_delete_lock = false to allow deletion."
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

# Azure deployment scripts in a VNet need a storage account for their file
# share. The service mounts it with an account key, so key access stays on,
# and only the installer subnet can reach it.
resource "azurerm_storage_account" "installer" {
  name                            = "btsbi${random_string.storage_suffix.result}"
  resource_group_name             = var.resource_group_name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  account_kind                    = "StorageV2"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  shared_access_key_enabled       = true
  allow_nested_items_to_be_public = false

  network_rules {
    default_action             = "Deny"
    bypass                     = ["AzureServices"]
    virtual_network_subnet_ids = [azurerm_subnet.installer.id]
  }

  tags = local.common_tags
}

resource "azurerm_role_assignment" "installer_storage" {
  scope                = azurerm_storage_account.installer.id
  role_definition_name = "Storage File Data Privileged Contributor"
  principal_id         = azurerm_user_assigned_identity.installer.principal_id
  principal_type       = "ServicePrincipal"
}
