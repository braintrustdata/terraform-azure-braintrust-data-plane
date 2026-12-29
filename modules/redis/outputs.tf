output "redis_id" {
  description = "The ID of the Redis instance that Braintrust services use"
  value       = local.active_redis.id
}

output "redis_hostname" {
  description = "The hostname of the Redis instance that Braintrust services use"
  value       = local.active_redis.hostname
}

output "redis_ssl_port" {
  description = "The TLS port of the Redis instance that Braintrust services use"
  value       = local.active_redis.port
}

output "redis_password_secret_id" {
  description = "The ID of the Key Vault secret for the Redis Cache password"
  value       = azurerm_key_vault_secret.redis_password.id
}

output "redis_password_secret_name" {
  description = "The name of the Key Vault secret for the Redis Cache password"
  value       = azurerm_key_vault_secret.redis_password.name
}

output "redis_application_security_group_name" {
  value       = azurerm_application_security_group.main_redis_endpoint.name
  description = "Name of the redis application security group"
}

output "redis_connection_string_secret_name" {
  description = "Key Vault secret containing the active Redis connection string."
  value       = azurerm_key_vault_secret.redis_connection_string.name
}
