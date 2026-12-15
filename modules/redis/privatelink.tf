resource "azurerm_private_endpoint" "redis" {
  name                          = "${var.deployment_name}-redis"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  subnet_id                     = var.private_endpoint_subnet_id
  custom_network_interface_name = "${var.deployment_name}-redis"
  tags                          = local.tags

  private_dns_zone_group {
    name                 = "redis"
    private_dns_zone_ids = [var.existing_redis_private_dns_zone_id != "" ? var.existing_redis_private_dns_zone_id : azurerm_private_dns_zone.redis[0].id]
  }

  private_service_connection {
    name                           = "${var.deployment_name}-redis"
    private_connection_resource_id = azurerm_redis_cache.redis.id
    is_manual_connection           = false
    subresource_names              = ["redisCache"]
  }
}

resource "azurerm_private_dns_zone" "redis" {
  # https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-dns
  count               = var.existing_redis_private_dns_zone_id == "" ? 1 : 0
  name                = "redis.cache.windows.net"
  resource_group_name = var.resource_group_name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "redis" {
  count                 = var.existing_redis_private_dns_zone_id == "" ? 1 : 0
  name                  = "redis"
  private_dns_zone_name = azurerm_private_dns_zone.redis[0].name
  virtual_network_id    = var.virtual_network_id
  resource_group_name   = var.resource_group_name
  tags                  = local.tags
}
resource "azurerm_application_security_group" "main_redis_endpoint" {
  name                = "${var.deployment_name}-redis"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.tags
}

resource "azurerm_private_endpoint_application_security_group_association" "main_redis_endpoint" {
  private_endpoint_id           = azurerm_private_endpoint.redis.id
  application_security_group_id = azurerm_application_security_group.main_redis_endpoint.id
}

resource "azurerm_private_endpoint" "managed_redis" {
  count = var.create_managed_redis ? 1 : 0

  name                          = "${var.deployment_name}-managed-redis"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  subnet_id                     = var.private_endpoint_subnet_id
  custom_network_interface_name = "${var.deployment_name}-managed-redis"
  tags                          = local.tags

  private_dns_zone_group {
    name                 = "managed-redis"
    private_dns_zone_ids = [var.existing_managed_redis_private_dns_zone_id != "" ? var.existing_managed_redis_private_dns_zone_id : azurerm_private_dns_zone.managed_redis[0].id]
  }

  private_service_connection {
    name                           = "${var.deployment_name}-managed-redis"
    private_connection_resource_id = azurerm_managed_redis.redis[0].id
    is_manual_connection           = false
    subresource_names              = ["redisEnterprise"]
  }
}

resource "azurerm_private_dns_zone" "managed_redis" {
  count               = var.create_managed_redis && var.existing_managed_redis_private_dns_zone_id == "" ? 1 : 0
  name                = "privatelink.redis.azure.net"
  resource_group_name = var.resource_group_name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "managed_redis" {
  count                 = var.create_managed_redis && var.existing_managed_redis_private_dns_zone_id == "" ? 1 : 0
  name                  = "managed-redis"
  private_dns_zone_name = azurerm_private_dns_zone.managed_redis[0].name
  virtual_network_id    = var.virtual_network_id
  resource_group_name   = var.resource_group_name
  tags                  = local.tags
}

resource "azurerm_private_endpoint_application_security_group_association" "managed_redis_endpoint" {
  count                         = var.create_managed_redis ? 1 : 0
  private_endpoint_id           = azurerm_private_endpoint.managed_redis[0].id
  application_security_group_id = azurerm_application_security_group.main_redis_endpoint.id
}
