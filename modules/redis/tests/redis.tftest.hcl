mock_provider "azurerm" {
  mock_resource "azurerm_redis_cache" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Cache/redis/old", hostname = "old.redis.cache.windows.net", ssl_port = 6380, primary_access_key = "oldkey" }
  }
  mock_resource "azurerm_managed_redis" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Cache/redisEnterprise/new", hostname = "new.eastus2.redis.azure.net", default_database = { port = 10000, primary_access_key = "newkey" } }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/zone" }
  }
  mock_resource "azurerm_private_endpoint" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/privateEndpoints/pe" }
  }
  mock_resource "azurerm_application_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/applicationSecurityGroups/asg" }
  }
}

variables {
  deployment_name            = "test"
  resource_group_name        = "rg"
  location                   = "eastus2"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/pe"
  virtual_network_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv"
}

run "default_uses_cache_for_redis" {
  command = apply
  assert {
    condition     = length(azurerm_managed_redis.redis) == 0 && length(azurerm_private_endpoint.managed_redis) == 0 && length(azurerm_private_dns_zone.managed_redis) == 0
    error_message = "managed redis created by default"
  }
  assert {
    condition     = azurerm_key_vault_secret.redis_connection_string.value == "rediss://:oldkey@old.redis.cache.windows.net:6380" && output.redis_hostname == "old.redis.cache.windows.net"
    error_message = "default not cache for redis"
  }
}

run "create_only_keeps_old_secret" {
  command = apply
  variables { create_managed_redis = true }
  assert {
    condition     = length(azurerm_managed_redis.redis) == 1 && length(azurerm_private_dns_zone.managed_redis) == 1 && length(azurerm_private_endpoint_application_security_group_association.managed_redis_endpoint) == 1
    error_message = "managed redis side not created"
  }
  assert {
    condition     = azurerm_key_vault_secret.redis_connection_string.value == "rediss://:oldkey@old.redis.cache.windows.net:6380"
    error_message = "secret moved before use_managed_redis"
  }
}

run "use_switches_secret_and_outputs" {
  command = apply
  variables {
    create_managed_redis = true
    use_managed_redis    = true
  }
  assert {
    condition     = azurerm_key_vault_secret.redis_connection_string.value == "rediss://:newkey@new.eastus2.redis.azure.net:10000" && azurerm_key_vault_secret.redis_password.value == "newkey"
    error_message = "secrets not switched"
  }
  assert {
    condition     = output.redis_hostname == "new.eastus2.redis.azure.net" && output.redis_ssl_port == 10000
    error_message = "outputs not switched"
  }
}

run "existing_zone_skips_new_zone" {
  command = apply
  variables {
    create_managed_redis                       = true
    existing_managed_redis_private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/privatelink.redis.azure.net"
  }
  assert {
    condition     = length(azurerm_private_dns_zone.managed_redis) == 0
    error_message = "zone created despite existing id"
  }
}
