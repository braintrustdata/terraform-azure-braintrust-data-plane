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
      # Apply static settings (including pg_cron) before Helm database initialization.
      # AzureRM waits for each restart; changing static settings can interrupt traffic.
      restart_server_on_configuration_value_change = true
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

# Used with enable_loop_runtime = true, for the sandbox private DNS link, and
# with aks_gateway_api, for the AKS Gateway API settings. AzAPI does not read
# the azurerm block above, so give it the same subscription, tenant and
# credentials.
provider "azapi" {
  subscription_id = "<your-azure-subscription-id>"
  tenant_id       = "<your-azure-tenant-id>"
}

# The Sandbox Service cluster, used only with enable_loop_runtime = true. The
# module creates the Sandbox Service installer Job there with this provider.
# Its API server accepts Entra ID tokens for the AKS server application.
# kubelogin renews the token from your Azure CLI sign-in, because an apply can
# create the cluster and then wait up to two hours for the installer Job.
# Install kubelogin with `az aks install-cli` or `brew install Azure/kubelogin/kubelogin`.
# For a service principal or managed identity runner, use `--login spn` or
# `--login msi`, or `--login azd`/`--login workloadidentity` as appropriate.
provider "kubernetes" {
  alias                  = "sandbox_service"
  host                   = try(module.braintrust.sandbox_service_kubernetes.host, null)
  cluster_ca_certificate = try(base64decode(module.braintrust.sandbox_service_kubernetes.cluster_ca_certificate), null)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "kubelogin"
    # 6dae42f8-... is the Entra server application shared by every AKS cluster.
    args = ["get-token", "--login", "azurecli", "--server-id", "6dae42f8-4368-4678-94ff-3960e28e3630"]
  }
}
