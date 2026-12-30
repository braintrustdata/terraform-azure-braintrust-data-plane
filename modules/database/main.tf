locals {
  db_name    = "${var.deployment_name}-database"
  pg_db_name = "braintrust"
  pg_user    = "postgres"
  tags = merge(
    {
      BraintrustDeploymentName = var.deployment_name
    },
    var.custom_tags
  )
}

resource "azurerm_postgresql_flexible_server" "main" {
  # PostgreSQL validates CMK access with this identity during server creation.
  depends_on = [azurerm_role_assignment.crypto_service_encryption_user]

  name                = local.db_name
  resource_group_name = var.resource_group_name

  location = var.location
  version  = var.postgres_version

  public_network_access_enabled = false

  administrator_login    = local.pg_user
  administrator_password = azurerm_key_vault_secret.postgres_password.value

  sku_name          = var.postgres_sku_name
  auto_grow_enabled = true
  storage_mb        = var.postgres_storage_mb
  storage_tier      = var.postgres_storage_tier

  backup_retention_days = 7

  authentication {
    password_auth_enabled = true
  }

  high_availability {
    mode = "SameZone"
  }

  customer_managed_key {
    key_vault_key_id                  = azurerm_key_vault_key.postgres_cmk.id
    primary_user_assigned_identity_id = azurerm_user_assigned_identity.main.id
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.main.id]
  }

  tags = local.tags

  lifecycle {
    ignore_changes = [
      high_availability[0].standby_availability_zone,
      zone,
      storage_mb,
      storage_tier,
    ]
  }
}

resource "azurerm_postgresql_flexible_server_database" "main" {
  # The endpoint association also updates PostgreSQL networking.
  depends_on = [azurerm_private_endpoint_application_security_group_association.main_db_endpoint]

  name      = local.pg_db_name
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

resource "azurerm_key_vault_secret" "postgres_password" {
  name         = "postgres-password"
  value        = random_password.postgres_password.result
  key_vault_id = var.key_vault_id
  tags         = local.tags
}

resource "azurerm_key_vault_secret" "postgres_connection_string" {
  # Publish the application connection reference after the static configuration
  # and provider-managed restarts complete.
  depends_on = [azurerm_postgresql_flexible_server_configuration.pg_cron_db]

  name         = "postgres-connection-string"
  value        = "postgres://${local.pg_user}:${azurerm_key_vault_secret.postgres_password.value}@${azurerm_postgresql_flexible_server.main.fqdn}:5432/${local.pg_db_name}?sslmode=require"
  key_vault_id = var.key_vault_id
  tags         = local.tags
}

resource "random_password" "postgres_password" {
  length  = 16
  special = false
}

resource "azurerm_key_vault_key" "postgres_cmk" {
  name         = "${local.db_name}-cmk"
  key_vault_id = var.key_vault_id
  key_type     = "RSA"
  key_size     = 4096
  tags         = local.tags

  key_opts = [
    "decrypt",
    "encrypt",
    "sign",
    "unwrapKey",
    "verify",
    "wrapKey",
  ]
}

# Private endpoint and security-group association changes can make PostgreSQL busy.
# Apply settings after both, and reset them before changing either during teardown.
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  # Allow extensions before preloading them. With the provider restart feature
  # enabled, pg_cron is running before cron.database_name is configured below.
  depends_on = [azurerm_postgresql_flexible_server_configuration.allow_extensions]

  name      = "shared_preload_libraries"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "pg_stat_statements,pg_hint_plan,pg_cron"
}

resource "azurerm_postgresql_flexible_server_configuration" "allow_extensions" {
  depends_on = [azurerm_private_endpoint_application_security_group_association.main_db_endpoint]

  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "pg_stat_statements,pg_hint_plan,pg_cron,pg_partman"
}

resource "azurerm_postgresql_flexible_server_configuration" "pg_cron_db" {
  depends_on = [azurerm_postgresql_flexible_server_configuration.extensions]

  name      = "cron.database_name"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = azurerm_postgresql_flexible_server_database.main.name
}

resource "azurerm_postgresql_flexible_server_configuration" "statement_timeout" {
  depends_on = [azurerm_private_endpoint_application_security_group_association.main_db_endpoint]

  name      = "statement_timeout"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "3600000"
}

resource "azurerm_postgresql_flexible_server_configuration" "collector_database_activity" {
  depends_on = [azurerm_private_endpoint_application_security_group_association.main_db_endpoint]

  name      = "metrics.collector_database_activity"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "ON"
}

resource "azurerm_postgresql_flexible_server_configuration" "autovacuum_diagnostics" {
  depends_on = [azurerm_private_endpoint_application_security_group_association.main_db_endpoint]

  name      = "metrics.autovacuum_diagnostics"
  server_id = azurerm_postgresql_flexible_server.main.id
  value     = "ON"
}
