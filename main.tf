locals {
  key_vault_id                   = var.key_vault_id != null ? var.key_vault_id : module.kms[0].key_vault_id
  vnet_id                        = var.existing_vnet.id == "" ? module.main_vnet[0].vnet_id : var.existing_vnet.id
  services_subnet_id             = var.existing_vnet.id == "" ? module.main_vnet[0].services_subnet_id : var.existing_vnet.services_subnet_id
  private_endpoint_subnet_id     = var.existing_vnet.id == "" ? module.main_vnet[0].private_endpoint_subnet_id : var.existing_vnet.private_endpoint_subnet_id
  private_link_service_subnet_id = var.existing_vnet.id == "" ? module.main_vnet[0].private_link_service_subnet_id : null
  resource_group_name            = var.existing_resource_group_name == "" ? azurerm_resource_group.main[0].name : data.azurerm_resource_group.existing[0].name
  resource_group_id              = var.existing_resource_group_name == "" ? azurerm_resource_group.main[0].id : data.azurerm_resource_group.existing[0].id

  tags = merge(
    {
      BraintrustDeploymentName = var.deployment_name
    },
    var.custom_tags
  )
}

data "azurerm_resource_group" "existing" {
  count = var.existing_resource_group_name != "" ? 1 : 0
  name  = var.existing_resource_group_name
}

resource "azurerm_resource_group" "main" {
  count = var.existing_resource_group_name == "" ? 1 : 0

  name     = var.deployment_name
  location = var.location
  tags     = local.tags
}

module "kms" {
  source = "./modules/kms"
  count  = var.key_vault_id == null ? 1 : 0

  deployment_name            = var.deployment_name
  resource_group_name        = local.resource_group_name
  location                   = var.location
  virtual_network_id         = local.vnet_id
  private_endpoint_subnet_id = local.private_endpoint_subnet_id
  custom_tags                = var.custom_tags

  key_vault_network_access = var.key_vault_network_access

  grant_terraform_key_vault_administrator        = var.grant_terraform_key_vault_administrator
  terraform_key_vault_administrator_principal_id = var.terraform_key_vault_administrator_principal_id
}

module "main_vnet" {
  source = "./modules/vnet"
  count  = var.existing_vnet.id == "" ? 1 : 0

  deployment_name     = var.deployment_name
  resource_group_name = local.resource_group_name
  location            = var.location

  vnet_name                    = "main"
  vnet_address_space_cidr      = var.vnet_address_space_cidr
  services_subnet_cidr         = var.services_subnet_cidr
  private_endpoint_subnet_cidr = var.private_endpoint_subnet_cidr
  enable_front_door            = var.enable_front_door
  custom_tags                  = var.custom_tags
}

module "k8s" {
  source = "./modules/k8s"
  count  = var.create_aks_cluster ? 1 : 0

  deployment_name           = var.deployment_name
  resource_group_name       = local.resource_group_name
  resource_group_id         = local.resource_group_id
  services_subnet_id        = local.services_subnet_id
  brainstore_pool_vm_size   = var.aks_brainstore_pool_vm_size
  brainstore_pool_max_count = var.aks_brainstore_pool_max_count
  brainstore_pool_min_count = var.aks_brainstore_pool_min_count
  services_pool_vm_size     = var.aks_services_pool_vm_size
  services_pool_max_count   = var.aks_services_pool_max_count
  services_pool_min_count   = var.aks_services_pool_min_count
  system_pool_vm_size       = var.aks_system_pool_vm_size
  workload_identity         = var.workload_identity
  authentication            = var.aks_authentication
  gateway_api_enabled       = var.aks_gateway_api == null ? null : var.aks_gateway_api.enabled
  location                  = var.location
  key_vault_id              = local.key_vault_id
  storage_account_id        = module.storage.storage_account_id
  custom_tags               = var.custom_tags
}

module "database" {
  source = "./modules/database"

  deployment_name     = var.deployment_name
  resource_group_name = local.resource_group_name
  location            = var.location

  postgres_sku_name     = var.postgres_sku_name
  postgres_storage_mb   = var.postgres_storage_mb
  postgres_version      = var.postgres_version
  postgres_storage_tier = var.postgres_storage_tier

  vnet_id                    = local.vnet_id
  private_endpoint_subnet_id = local.private_endpoint_subnet_id
  key_vault_id               = local.key_vault_id

  existing_postgres_private_dns_zone_id = var.existing_postgres_private_dns_zone_id
  custom_tags                           = var.custom_tags
}

module "redis" {
  source = "./modules/redis"

  deployment_name     = var.deployment_name
  resource_group_name = local.resource_group_name
  location            = var.location

  redis_sku_name = var.redis_sku_name
  redis_family   = var.redis_family
  redis_capacity = var.redis_capacity
  redis_version  = var.redis_version

  virtual_network_id         = local.vnet_id
  private_endpoint_subnet_id = local.private_endpoint_subnet_id
  key_vault_id               = local.key_vault_id

  existing_redis_private_dns_zone_id = var.existing_redis_private_dns_zone_id
  custom_tags                        = var.custom_tags
}

module "storage" {
  source = "./modules/storage"

  resource_group_name        = local.resource_group_name
  deployment_name            = var.deployment_name
  location                   = var.location
  vnet_id                    = local.vnet_id
  private_endpoint_subnet_id = local.private_endpoint_subnet_id
  key_vault_id               = local.key_vault_id
  create_storage_container   = var.create_storage_container

  existing_blob_private_dns_zone_id = var.existing_blob_private_dns_zone_id
  custom_tags                       = var.custom_tags
}

module "front_door" {
  source = "./modules/front_door"
  count  = var.enable_front_door ? 1 : 0

  resource_group_name                 = local.resource_group_name
  deployment_name                     = var.deployment_name
  location                            = var.location
  api_backend_address                 = var.front_door_api_backend_address
  api_backend_port                    = var.front_door_api_backend_port
  load_balancer_frontend_ip_config_id = var.front_door_load_balancer_frontend_ip_config_id
  private_link_service_subnet_id      = local.private_link_service_subnet_id
  custom_tags                         = var.custom_tags

  # The Private Link Service attaches to the AKS internal load balancer, which
  # the module receives only as an ID. Azure refuses to delete a load balancer
  # with a Private Link Service, so a destroy must remove Front Door and the
  # Private Link Service before the cluster. The module has no data sources.
  depends_on = [module.k8s]
}

# Used for encrypting function env secrets. Function environment secrets can be specified
# per org, project, or function and are exposed to functions as environment variables.
resource "azurerm_key_vault_secret" "function_secret" {
  name         = "function-secret-key"
  value        = random_password.function_secret.result
  key_vault_id = local.key_vault_id
  tags         = local.tags
}

resource "random_password" "function_secret" {
  length  = 32
  special = true
}

locals {
  brainstore_license_key_secret_name = coalesce(var.existing_brainstore_license_key_secret_name, "brainstore-license-key")
  brainstore_license_key_secret_id = var.existing_brainstore_license_key_secret_name != null ? (
    "${local.key_vault_id}/secrets/${var.existing_brainstore_license_key_secret_name}"
  ) : azurerm_key_vault_secret.brainstore_license_key[0].resource_versionless_id
}

resource "azurerm_key_vault_secret" "brainstore_license_key" {
  count = var.existing_brainstore_license_key_secret_name == null ? 1 : 0

  name         = "brainstore-license-key"
  value        = var.brainstore_license_key
  key_vault_id = local.key_vault_id
  tags         = local.tags
  # Preserve later customer rotations. Empty-then-populate is supported only
  # with Loop disabled. Existing customer secrets use the reference path above.
  lifecycle {
    ignore_changes = [
      value
    ]
  }
}

#----------------------------------------------------------------------------------------------
# Sandbox Service (Loop sandboxes)
#----------------------------------------------------------------------------------------------
locals {
  sandbox_managed_vnet        = var.existing_vnet.id == ""
  sandbox_vnet_name           = local.sandbox_managed_vnet ? module.main_vnet[0].vnet_name : var.existing_vnet.name
  sandbox_vnet_resource_group = local.sandbox_managed_vnet ? local.resource_group_name : element(split("/", var.existing_vnet.id), 4)

  sandbox_services_subnet_cidr  = local.sandbox_managed_vnet ? module.main_vnet[0].services_subnet_cidr : try(var.sandbox_service_existing_vnet_cidrs.services_subnet_cidr, null)
  sandbox_private_endpoint_cidr = local.sandbox_managed_vnet ? module.main_vnet[0].private_endpoint_subnet_cidr : try(var.sandbox_service_existing_vnet_cidrs.private_endpoint_subnet_cidr, null)

  # Default layout for the managed VNet (10.175.0.0/20 shown):
  #   services        10.175.0.0/21   (modules/vnet)
  #   private-endpt   10.175.8.0/26   (modules/vnet)
  #   private-link    10.175.8.64/26  (modules/vnet)
  #   sandbox nodes   10.175.12.0/22
  sandbox_nodes_subnet_cidr = try(coalesce(
    var.sandbox_service_nodes_subnet_cidr,
    local.sandbox_managed_vnet ? cidrsubnet(module.main_vnet[0].vnet_address_space, 2, 3) : null,
  ), null)
  sandbox_loop_egress_gateway_ip = try(coalesce(
    var.sandbox_service_loop_egress_gateway_ip,
    local.sandbox_services_subnet_cidr != null ? cidrhost(local.sandbox_services_subnet_cidr, -6) : null,
  ), null)
  # Loop uses its own identity for Brainstore, code bundles and client TLS.
  # Callers supplying an identity manage its federation and storage grants.
  # The explicit switch keeps resource counts known when caller-supplied IDs
  # are computed by another resource in the same plan. Null preserves the
  # previous automatic selection for callers with plan-known identity IDs.
  create_loop_runtime_identity = var.enable_loop_runtime && var.create_aks_cluster && (
    var.create_loop_runtime_identity != null ? var.create_loop_runtime_identity : var.sandbox_loop_runtime_principal_id == null
  )
  sandbox_loop_runtime_principal_id = try(coalesce(
    var.sandbox_loop_runtime_principal_id,
    local.create_loop_runtime_identity ? azurerm_user_assigned_identity.loop_runtime[0].principal_id : null,
  ), null)
}

locals {
  sandbox_loop_runtime_client_id = local.create_loop_runtime_identity ? azurerm_user_assigned_identity.loop_runtime[0].client_id : var.sandbox_loop_runtime_client_id
}

resource "azurerm_user_assigned_identity" "loop_runtime" {
  count               = local.create_loop_runtime_identity ? 1 : 0
  name                = "${var.deployment_name}-loop-runtime"
  location            = var.location
  resource_group_name = local.resource_group_name
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "loop_runtime" {
  count = local.create_loop_runtime_identity ? 1 : 0
  name  = "${var.deployment_name}-loop-runtime"

  user_assigned_identity_id = azurerm_user_assigned_identity.loop_runtime[0].id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = module.k8s[0].oidc_issuer_url
  # Must match the Helm release namespace and loopRuntime.serviceAccount.name.
  subject = "system:serviceaccount:${var.workload_identity.namespace}:${var.workload_identity.service_accounts.loop_runtime}"
}

resource "azurerm_role_assignment" "loop_runtime_storage" {
  for_each           = local.create_loop_runtime_identity ? module.storage.loop_runtime_container_ids : {}
  scope              = each.value
  role_definition_id = module.sandbox_service[0].blob_data_role_id
  principal_id       = azurerm_user_assigned_identity.loop_runtime[0].principal_id
  principal_type     = "ServicePrincipal"
}

module "sandbox_service" {
  source = "./modules/sandbox-service"
  count  = var.enable_loop_runtime ? 1 : 0

  deployment_name     = var.deployment_name
  version_tag         = var.sandbox_service_version_tag
  location            = var.location
  resource_group_name = local.resource_group_name
  resource_group_id   = local.resource_group_id

  vnet_id                  = local.vnet_id
  vnet_name                = local.sandbox_vnet_name
  vnet_resource_group_name = local.sandbox_vnet_resource_group
  nodes_subnet_cidr        = local.sandbox_nodes_subnet_cidr
  data_plane_subnet_cidrs  = [local.sandbox_services_subnet_cidr]

  private_endpoint_subnet_id   = local.private_endpoint_subnet_id
  private_endpoint_subnet_cidr = local.sandbox_private_endpoint_cidr
  blob_private_dns_zone_id     = module.storage.blob_private_dns_zone_id
  vault_private_dns_zone_id    = var.key_vault_id == null ? module.kms[0].private_dns_zone_id : var.sandbox_vault_private_dns_zone_id
  drain                        = var.sandbox_service_drain
  loop_egress_gateway_ip       = local.sandbox_loop_egress_gateway_ip

  kubernetes_version     = var.sandbox_service_kubernetes_version
  worker_vm_size         = var.sandbox_worker_vm_size
  worker_max_count       = var.sandbox_worker_max_count
  pod_cidr               = var.sandbox_service_pod_cidr
  checkpoint_delete_lock = var.sandbox_checkpoint_delete_lock

  key_vault_id                     = local.key_vault_id
  brainstore_license_key_secret_id = local.brainstore_license_key_secret_id
  license_key_revision             = var.brainstore_license_key_revision
  loop_runtime_principal_id        = local.sandbox_loop_runtime_principal_id
  operator_principal_ids           = var.sandbox_service_operator_principal_ids
  api_authorized_ip_ranges         = var.sandbox_service_api_authorized_ip_ranges
  grant_terraform_cluster_admin    = var.sandbox_service_grant_terraform_cluster_admin
  terraform_principal_id           = var.sandbox_service_terraform_principal_id

  custom_tags = var.custom_tags
}
