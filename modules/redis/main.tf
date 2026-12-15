locals {
  tags = merge(
    {
      BraintrustDeploymentName = var.deployment_name
    },
    var.custom_tags
  )

  # Connection details of the Redis that Braintrust services use.
  active_redis = var.use_managed_redis ? {
    id         = azurerm_managed_redis.redis[0].id
    hostname   = azurerm_managed_redis.redis[0].hostname
    port       = azurerm_managed_redis.redis[0].default_database[0].port
    access_key = azurerm_managed_redis.redis[0].default_database[0].primary_access_key
    } : {
    id         = azurerm_redis_cache.redis.id
    hostname   = azurerm_redis_cache.redis.hostname
    port       = azurerm_redis_cache.redis.ssl_port
    access_key = azurerm_redis_cache.redis.primary_access_key
  }
}

resource "azurerm_redis_cache" "redis" {
  name                          = "${var.deployment_name}-redis"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  public_network_access_enabled = false
  capacity                      = var.redis_capacity
  family                        = var.redis_family
  sku_name                      = var.redis_sku_name
  minimum_tls_version           = "1.2"
  redis_version                 = var.redis_version
  tags                          = local.tags
}

resource "azurerm_managed_redis" "redis" {
  count = var.create_managed_redis ? 1 : 0

  name                      = "${var.deployment_name}-redis"
  location                  = var.location
  resource_group_name       = var.resource_group_name
  sku_name                  = var.managed_redis_sku_name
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
  value        = local.active_redis.access_key
  key_vault_id = var.key_vault_id
  tags         = local.tags
}

resource "azurerm_key_vault_secret" "redis_connection_string" {
  name         = "redis-connection-string"
  value        = "rediss://:${local.active_redis.access_key}@${local.active_redis.hostname}:${local.active_redis.port}"
  key_vault_id = var.key_vault_id
  tags         = local.tags
}
