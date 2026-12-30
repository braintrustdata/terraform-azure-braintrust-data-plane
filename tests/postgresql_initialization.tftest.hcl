mock_provider "azurerm" {
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/demo"
      principal_id = "00000000-0000-0000-0000-000000000003"
    }
  }
  mock_resource "azurerm_postgresql_flexible_server" {
    defaults = {
      id   = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.DBforPostgreSQL/flexibleServers/demo-database"
      fqdn = "demo-database.postgres.database.azure.com"
    }
  }
  mock_resource "azurerm_key_vault_key" {
    defaults = { id = "https://demo.vault.azure.net/keys/demo/00000000000000000000000000000001" }
  }
  mock_resource "azurerm_private_endpoint" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateEndpoints/demo" }
  }
  mock_resource "azurerm_application_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/applicationSecurityGroups/demo" }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.postgres.database.azure.com" }
  }
}
mock_provider "random" {}

variables {
  deployment_name            = "demo"
  resource_group_name        = "demo"
  location                   = "eastus2"
  postgres_sku_name          = "GP_Standard_D2s_v3"
  postgres_storage_mb        = 32768
  postgres_storage_tier      = "P4"
  postgres_version           = "17"
  vnet_id                    = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo/subnets/endpoint"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo"
}

run "static_configuration_and_application_reference" {
  command = apply
  module { source = "./modules/database" }
  assert {
    condition = (
      contains(split(",", azurerm_postgresql_flexible_server_configuration.allow_extensions.value), "pg_cron") &&
      contains(split(",", azurerm_postgresql_flexible_server_configuration.extensions.value), "pg_cron") &&
      azurerm_postgresql_flexible_server_configuration.pg_cron_db.value == azurerm_postgresql_flexible_server_database.main.name &&
      output.postgres_database_name == "braintrust" &&
      output.postgres_connection_string_secret_name == "postgres-connection-string"
    )
    error_message = "pg_cron must be allowed, preloaded and configured for the application database while retaining existing secret references."
  }
}
