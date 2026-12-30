# PostgreSQL initialization

Configure this in the deployment root's AzureRM provider. The reusable module
inherits provider features and cannot override them.

```hcl
provider "azurerm" {
  features {
    postgresql_flexible_server {
      restart_server_on_configuration_value_change = true
    }
  }
  # Include your subscription, authentication and registration settings.
}
```

This is AzureRM's default. The earlier example disabled it, leaving static
settings pending after a successful infrastructure apply. Helm database
initialization could then fail because `pg_cron` was not loaded.

The module now orders extension allowlisting before `shared_preload_libraries`,
then sets `cron.database_name` to the created `braintrust` database. It publishes
the PostgreSQL connection secret after these settings finish. Resource names
and Terraform addresses remain unchanged. AzureRM 5.15 serializes configuration
and database writes per server and waits for each static-setting restart.

## Updates and recovery

Static-setting writes can restart a running database, including creation and
reset of configuration resources on destroy. Review and schedule these changes.
The provider may restart more than once during initialization. This change does
not add a restart to every Terraform apply.

Changing only the provider feature does not repair an earlier pending restart
when there is no configuration diff. Before Helm migrations, confirm the server
is ready, both static settings have no pending restart, and `pg_cron` is loaded.
For an already affected server, an authorized operator should perform one
controlled restart and verify the settings before retrying migrations. Do not
taint or replace the database to clear the condition.

## Evidence and remaining qualification

Offline tests verify configured values and Terraform graph dependencies on both
supported Terraform versions. AzureRM behavior was checked against its
[5.15.0 configuration writer](https://github.com/hashicorp/terraform-provider-azurerm/blob/v5.15.0/internal/services/postgres/resources/postgresql_flexible_server_configuration/r_create.go)
and [database writer](https://github.com/hashicorp/terraform-provider-azurerm/blob/v5.15.0/internal/services/postgres/resources/postgresql_flexible_server_database/r_create.go).

Before release, prove a clean infrastructure apply followed by Helm migrations
without a manual restart. Record restart count and duration, verify both settings
have no pending restart, run a no-op apply, and test an approved static-setting
update. No live deployment was performed for this correction.
