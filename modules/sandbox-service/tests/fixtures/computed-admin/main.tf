terraform {
  required_version = ">= 1.10.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.15.0, < 6.0.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = ">= 2.0.0, < 3.0.0"
    }
    http = {
      source  = "hashicorp/http"
      version = ">= 3.4.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.31, < 4.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.9"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.7.0"
    }
  }
}

# Mocked by terraform test. principal_id stays unknown during planning.
resource "azurerm_user_assigned_identity" "ci" {
  name                = "ci-runner"
  location            = "eastus2"
  resource_group_name = "demo"
}

module "sandbox_service" {
  source = "../../.."
  providers = {
    azurerm    = azurerm
    azapi      = azapi
    kubernetes = kubernetes
    http       = http
    time       = time
    random     = random
  }
  deployment_name                  = "demo_dp"
  version_tag                      = "v2.26.0"
  location                         = "eastus2"
  resource_group_name              = "demo"
  resource_group_id                = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo"
  vnet_id                          = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main"
  vnet_name                        = "demo-main"
  nodes_subnet_cidr                = "10.175.12.0/22"
  data_plane_subnet_cidrs          = ["10.175.0.0/21"]
  private_endpoint_subnet_id       = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/virtualNetworks/demo-main/subnets/pe"
  private_endpoint_subnet_cidr     = "10.175.8.0/26"
  vault_private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  blob_private_dns_zone_id         = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
  loop_egress_gateway_ip           = "10.175.7.250"
  key_vault_id                     = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv"
  brainstore_license_key_secret_id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/demo/providers/Microsoft.KeyVault/vaults/demo-kv/secrets/brainstore-license-key"
  loop_runtime_principal_id        = "00000000-0000-0000-0000-0000000000aa"

  grant_terraform_cluster_admin = true
  terraform_principal_id        = azurerm_user_assigned_identity.ci.principal_id
  operator_principal_ids        = ["00000000-0000-0000-0000-0000000000ff"]
}
