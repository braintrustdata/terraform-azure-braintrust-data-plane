# The installer runs inside the VNet because the cluster API is private. AWS
# uses two Lambdas invoked by aws_lambda_invocation; GCP uses a Cloud Run job.
# Azure uses a Container Apps job on a delegated installer subnet.
#
# TLS: the installer generates persistent CAs and mTLS bundles directly in Key
# Vault. Terraform creates the secret containers only so it can scope access to
# them; private keys never enter Terraform state.

locals {
  tls_secret_names = {
    seed   = "${local.name_prefix}-sandbox-tls-seed"
    server = "${local.name_prefix}-sandbox-server-tls"
    client = "${local.name_prefix}-sandbox-client-tls"
  }

  installer_source_sha256 = filesha256("${path.module}/installer/installer.py")

  installer_config = {
    cluster_name           = azurerm_kubernetes_cluster.sandbox.name
    cluster_resource_group = var.resource_group_name
    subscription_id        = data.azurerm_client_config.current.subscription_id
    namespace              = local.namespace
    node_pool_name         = azurerm_kubernetes_cluster_node_pool.workers.name
    hostname               = local.hostname
    chart_url              = local.chart_url
    helm                   = { url = local.installer_versions.helm_url, sha256 = local.installer_versions.helm_sha256 }
    helm_timeout_seconds   = 780
    helm_values            = local.helm_values
    key_vault_uri          = data.azurerm_key_vault.main.vault_uri
    tls_secrets            = local.tls_secret_names
    license_key_secret_id  = var.brainstore_license_key_secret_id
    installer_sha256       = local.installer_source_sha256
  }
  installer_revision = sha256(jsonencode(local.installer_config))
}

data "azurerm_key_vault" "main" {
  name                = element(split("/", var.key_vault_id), length(split("/", var.key_vault_id)) - 1)
  resource_group_name = element(split("/", var.key_vault_id), 4)
}

resource "azurerm_key_vault_secret" "tls" {
  for_each     = local.tls_secret_names
  name         = each.value
  value        = "pending-installer"
  content_type = "application/json"
  key_vault_id = var.key_vault_id
  tags         = local.common_tags

  # The installer owns the value.
  lifecycle {
    ignore_changes = [value, content_type, tags]
  }
}

resource "azurerm_user_assigned_identity" "installer" {
  name                = "${local.cluster_name}-installer"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_role_assignment" "installer_cluster_admin" {
  scope                = azurerm_kubernetes_cluster.sandbox.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = azurerm_user_assigned_identity.installer.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "installer_tls" {
  for_each             = azurerm_key_vault_secret.tls
  scope                = each.value.resource_versionless_id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = azurerm_user_assigned_identity.installer.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "installer_license" {
  scope                = var.brainstore_license_key_secret_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.installer.principal_id
  principal_type       = "ServicePrincipal"
}

# Loop Runtime loads only the client bundle, through the main cluster's Key
# Vault CSI driver. It gets no access to the server bundle or seed.
resource "azurerm_role_assignment" "loop_runtime_client_tls" {
  scope                = azurerm_key_vault_secret.tls["client"].resource_versionless_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.loop_runtime_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_log_analytics_workspace" "installer" {
  name                = "${local.cluster_name}-installer"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.common_tags
}

resource "azurerm_container_app_environment" "installer" {
  name                           = "${local.cluster_name}-installer"
  location                       = var.location
  resource_group_name            = var.resource_group_name
  infrastructure_subnet_id       = azurerm_subnet.installer.id
  internal_load_balancer_enabled = true
  log_analytics_workspace_id     = azurerm_log_analytics_workspace.installer.id
  tags                           = local.common_tags

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  depends_on = [azurerm_subnet_network_security_group_association.installer]
}

resource "azurerm_container_app_job" "installer" {
  name                         = "${local.cluster_name}-installer"
  location                     = var.location
  resource_group_name          = var.resource_group_name
  container_app_environment_id = azurerm_container_app_environment.installer.id
  workload_profile_name        = "Consumption"
  replica_timeout_in_seconds   = 3000
  replica_retry_limit          = 0
  tags                         = local.common_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.installer.id]
  }

  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }

  template {
    container {
      name    = "installer"
      image   = local.installer_versions.image
      cpu     = 1
      memory  = "2Gi"
      command = ["python3", "-c", file("${path.module}/installer/installer.py")]

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.installer.client_id
      }
      env {
        name  = "SANDBOX_INSTALLER_MODE"
        value = "apply"
      }
      env {
        name  = "SANDBOX_INSTALLER_CONFIG"
        value = jsonencode(local.installer_config)
      }
    }
  }
}

# Start an execution whenever the installer inputs change, like
# aws_lambda_invocation.release and the GCP run_execution_token.
resource "terraform_data" "installer_revision" {
  triggers_replace = local.installer_revision
}

resource "azapi_resource_action" "install" {
  type        = "Microsoft.App/jobs@2024-03-01"
  resource_id = azurerm_container_app_job.installer.id
  action      = "start"
  method      = "POST"

  response_export_values = ["name"]

  lifecycle {
    replace_triggered_by = [terraform_data.installer_revision]
  }

  depends_on = [
    azurerm_role_assignment.installer_cluster_admin,
    azurerm_role_assignment.installer_tls,
    azurerm_role_assignment.installer_license,
    azurerm_role_assignment.dns_zone,
    azurerm_role_assignment.filesystems,
    azurerm_federated_identity_credential.dns,
    azurerm_federated_identity_credential.filesystems,
    azurerm_private_dns_zone_virtual_network_link.sandbox,
    azurerm_private_endpoint.checkpoints,
  ]
}

# Disabling the service drains workers and uninstalls the chart before the
# pool and cluster are deleted (AWS: lifecycle_scope = "CRUD").
resource "azapi_resource_action" "uninstall" {
  type        = "Microsoft.App/jobs@2024-03-01"
  resource_id = azurerm_container_app_job.installer.id
  action      = "start"
  method      = "POST"
  when        = "destroy"

  body = {
    containers = [{
      name    = "installer"
      image   = local.installer_versions.image
      command = ["python3", "-c", file("${path.module}/installer/installer.py")]
      env = [
        { name = "AZURE_CLIENT_ID", value = azurerm_user_assigned_identity.installer.client_id },
        { name = "SANDBOX_INSTALLER_MODE", value = "delete" },
        { name = "SANDBOX_INSTALLER_CONFIG", value = jsonencode(local.installer_config) },
      ]
      resources = { cpu = 1, memory = "2Gi" }
    }]
  }

  depends_on = [
    azurerm_role_assignment.installer_cluster_admin,
    azurerm_role_assignment.installer_tls,
    azurerm_kubernetes_cluster_node_pool.workers,
  ]
}

# TODO: the start action returns as soon as the execution is queued. Wait for
# it like the GCP module's data "http" "ready" check, or the installer result
# is not known at apply time and the destroy drain is not awaited. Options:
#   - poll Microsoft.App/jobs/executions/{name} until Succeeded/Failed from a
#     local-exec provisioner (needs az on the runner), or
#   - a small azapi/http polling data source with retries.
# Until then this check only warns.
check "installer_succeeded" {
  data "azapi_resource" "installer_execution" {
    type                   = "Microsoft.App/jobs/executions@2024-03-01"
    resource_id            = "${azurerm_container_app_job.installer.id}/executions/${azapi_resource_action.install.output.name}"
    response_export_values = ["properties.status"]
  }

  assert {
    condition     = try(data.azapi_resource.installer_execution.output.properties.status, "") == "Succeeded"
    error_message = "Sandbox Service installer execution has not succeeded yet. Check the Container Apps job execution logs."
  }
}
