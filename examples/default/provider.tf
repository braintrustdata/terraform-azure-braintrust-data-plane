provider "azurerm" {
  subscription_id = "<your-azure-subscription-id>"
  tenant_id       = "<your-azure-tenant-id>"
  features {
    # Preserve the previous plan-time location/resource-provider checks.
    enhanced_validation {
      locations          = true
      resource_providers = true
    }
    postgresql_flexible_server {
      # Don't restart when static server parameters change
      restart_server_on_configuration_value_change = false
    }
  }
  # Register the module's service namespaces explicitly; AzureRM 5 defaults to none.
  # An administrator can pre-register these and use an empty list for scoped deployments.
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.AlertsManagement",
    "Microsoft.Cache",
    "Microsoft.Cdn",
    "Microsoft.Compute",
    "Microsoft.ContainerService",
    "Microsoft.DBforPostgreSQL",
    "Microsoft.Insights",
    "Microsoft.KeyVault",
    "Microsoft.KubernetesConfiguration",
    "Microsoft.ManagedIdentity",
    "Microsoft.Monitor",
    "Microsoft.Network",
    "Microsoft.Storage",
  ]
  # Required when disabling Shared Key Authorisation
  storage_use_azuread = true
}
