locals {
  tags = merge(
    {
      BraintrustDeploymentName = var.deployment_name
    },
    var.custom_tags
  )
}

resource "azurerm_managed_redis" "redis" {
  name                      = "${var.deployment_name}-redis"
  location                  = var.location
  resource_group_name       = var.resource_group_name
  sku_name                  = var.redis_sku_name
  high_availability_enabled = true
  public_network_access     = "Disabled"
  tags                      = local.tags

  default_database {
    # Braintrust clients are not cluster-aware and run cross-slot EVAL/MULTI. Changing this recreates the database.
    clustering_policy = "NoCluster"
    # Services authenticate with the access key embedded in REDIS_URL.
    access_keys_authentication_enabled = true
    client_protocol                    = "Encrypted"
  }
}

resource "azurerm_key_vault_secret" "redis_password" {
  name         = "redis-password"
  value        = azurerm_managed_redis.redis.default_database[0].primary_access_key
  key_vault_id = var.key_vault_id
  tags         = local.tags
}

resource "azurerm_key_vault_secret" "redis_connection_string" {
  name         = "redis-connection-string"
  value        = "rediss://:${azurerm_managed_redis.redis.default_database[0].primary_access_key}@${azurerm_managed_redis.redis.hostname}:${azurerm_managed_redis.redis.default_database[0].port}"
  key_vault_id = var.key_vault_id
  tags         = local.tags
}
