# The installer runs inside the VNet because the cluster API is private. AWS
# invokes Lambdas with aws_lambda_invocation and GCP runs a Cloud Run job; here
# an Azure deployment script (Azure CLI container) runs installer/installer.py.
# ARM waits for the script, so the apply fails if the install fails.
#
# TLS: the installer generates persistent CAs and mTLS bundles directly in Key
# Vault. Terraform creates the secrets with a placeholder only so it can scope
# access to each one; private keys never enter Terraform state.

locals {
  key_vault_name           = element(split("/", var.key_vault_id), length(split("/", var.key_vault_id)) - 1)
  license_key_secret_name  = element(split("/", var.brainstore_license_key_secret_id), length(split("/", var.brainstore_license_key_secret_id)) - 1)
  installer_script_storage = azurerm_storage_account.installer.name

  tls_secret_names = {
    seed        = "${local.name_prefix}-sandbox-tls-seed"
    server      = "${local.name_prefix}-sandbox-server-tls"
    client      = "${local.name_prefix}-sandbox-client-tls"
    client_cert = "${local.name_prefix}-sandbox-client-cert"
    client_key  = "${local.name_prefix}-sandbox-client-key"
    server_ca   = "${local.name_prefix}-sandbox-server-ca"
  }
  # Loop Runtime mounts only these, through the Key Vault CSI driver.
  loop_runtime_tls_secrets = ["client_cert", "client_key", "server_ca"]

  installer_source = file("${path.module}/installer/installer.py")

  installer_config = {
    subscription_id         = data.azurerm_client_config.current.subscription_id
    resource_group          = var.resource_group_name
    cluster_name            = azurerm_kubernetes_cluster.sandbox.name
    namespace               = local.namespace
    hostname                = local.hostname
    chart_url               = local.chart_url
    helm                    = { url = local.installer_versions.helm_url, sha256 = local.installer_versions.helm_sha256 }
    helm_timeout_seconds    = 780
    helm_values             = local.helm_values
    key_vault_name          = local.key_vault_name
    tls_secrets             = local.tls_secret_names
    license_key_secret_name = local.license_key_secret_name
    external_dns = {
      client_id       = azurerm_user_assigned_identity.dns.client_id
      tenant_id       = data.azurerm_client_config.current.tenant_id
      subscription_id = data.azurerm_client_config.current.subscription_id
      resource_group  = var.resource_group_name
    }
  }
  installer_revision = sha256(jsonencode([local.installer_config, sha256(local.installer_source)]))

  # Deployment scripts run bash in the Azure CLI image. The Azure CLI's own
  # Python ships cryptography and PyYAML, which the installer needs.
  installer_script = <<-EOT
    set -euo pipefail
    work="$(mktemp -d)"
    echo '${base64gzip(local.installer_source)}' | base64 -d | gunzip > "$work/installer.py"
    for python in /usr/lib64/az/bin/python3 /usr/lib/az/bin/python3 /opt/az/bin/python3 python3; do
      if command -v "$python" >/dev/null 2>&1 && "$python" -c 'import cryptography, yaml' 2>/dev/null; then
        exec "$python" "$work/installer.py" "$SANDBOX_INSTALLER_MODE"
      fi
    done
    echo "No Python with cryptography and PyYAML in the Azure CLI image" >&2
    exit 1
  EOT

  tls_placeholder = "pending-installer"

  installer_properties = {
    azCliVersion      = var.azure_cli_version
    scriptContent     = local.installer_script
    timeout           = "PT1H"
    retentionInterval = "PT1H"
    # Keep the container and its logs when a run fails.
    cleanupPreference = "OnSuccess"
    containerSettings = {
      subnetIds = [{ id = azurerm_subnet.installer.id }]
    }
    storageAccountSettings = {
      storageAccountName = local.installer_script_storage
      storageAccountKey  = azurerm_storage_account.installer.primary_access_key
    }
  }
}

# Created through ARM, which never returns secret values, so the keys the
# installer writes here never enter Terraform state. The installer owns the
# value after creation.
resource "azapi_resource" "tls" {
  for_each  = local.tls_secret_names
  type      = "Microsoft.KeyVault/vaults/secrets@2023-07-01"
  name      = each.value
  parent_id = var.key_vault_id

  body = {
    properties = { contentType = "text/plain", value = local.tls_placeholder }
  }

  lifecycle {
    ignore_changes = [body, tags]
  }
}

resource "azurerm_user_assigned_identity" "installer" {
  name                = "${local.cluster_name}-installer"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_role_assignment" "installer_cluster" {
  for_each = toset([
    # Kubernetes administration through Azure RBAC.
    "Azure Kubernetes Service RBAC Cluster Admin",
    # Cluster CA and private API address (az aks get-credentials).
    "Azure Kubernetes Service Cluster User Role",
  ])
  scope                = azurerm_kubernetes_cluster.sandbox.id
  role_definition_name = each.value
  principal_id         = azurerm_user_assigned_identity.installer.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "installer_tls" {
  for_each             = azapi_resource.tls
  scope                = each.value.id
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

# Loop Runtime gets the client certificate, key and server CA only; not the
# server bundle or the CA seed.
resource "azurerm_role_assignment" "loop_runtime_client_tls" {
  for_each             = toset(local.loop_runtime_tls_secrets)
  scope                = azapi_resource.tls[each.value].id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.loop_runtime_principal_id
  principal_type       = "ServicePrincipal"
}

# Replace this to re-run an unchanged install after a failure, for example
# when the worker rollout outlived the installer's wait:
#   terraform apply -replace='module.sandbox_service[0].terraform_data.installer_run'
resource "terraform_data" "installer_run" {
  triggers_replace = local.installer_revision
}

resource "azapi_resource" "install" {
  type      = "Microsoft.Resources/deploymentScripts@2023-08-01"
  name      = "${local.cluster_name}-install"
  parent_id = var.resource_group_id
  location  = var.location
  tags      = local.common_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.installer.id]
  }

  body = {
    kind = "AzureCLI"
    properties = merge(local.installer_properties, {
      forceUpdateTag = sha256("${local.installer_revision}/${terraform_data.installer_run.id}")
      environmentVariables = [
        { name = "SANDBOX_INSTALLER_MODE", value = "apply" },
        { name = "SANDBOX_INSTALLER_CONFIG", value = jsonencode(local.installer_config) },
      ]
    })
  }

  response_export_values = ["properties.outputs"]

  timeouts {
    create = "70m"
    update = "70m"
    delete = "30m"
  }

  depends_on = [
    azurerm_role_assignment.installer_cluster,
    azurerm_role_assignment.installer_tls,
    azurerm_role_assignment.installer_license,
    azurerm_role_assignment.installer_storage,
    azurerm_role_assignment.dns_zone,
    azurerm_role_assignment.dns_zone_reader,
    azurerm_role_assignment.kubelet_checkpoints,
    azurerm_federated_identity_credential.dns,
    azurerm_private_dns_zone_virtual_network_link.sandbox,
    azurerm_private_endpoint.checkpoints,
    azurerm_subnet_network_security_group_association.installer,
    azurerm_subnet_nat_gateway_association.installer,
    azurerm_kubernetes_cluster_node_pool.workers,
  ]
}

# Destroy: drain workers and uninstall the chart before Terraform deletes the
# pool or cluster (AWS: aws_lambda_invocation lifecycle_scope = "CRUD"). The
# PUT is a long-running operation that completes when the script does, so a
# refused drain fails the destroy before anything is deleted.
resource "azapi_resource_action" "uninstall" {
  type        = "Microsoft.Resources/deploymentScripts@2023-08-01"
  resource_id = "${var.resource_group_id}/providers/Microsoft.Resources/deploymentScripts/${local.cluster_name}-uninstall"
  method      = "PUT"
  when        = "destroy"

  body = {
    kind     = "AzureCLI"
    location = var.location
    identity = {
      type                   = "UserAssigned"
      userAssignedIdentities = { (azurerm_user_assigned_identity.installer.id) = {} }
    }
    properties = merge(local.installer_properties, {
      environmentVariables = [
        { name = "SANDBOX_INSTALLER_MODE", value = "delete" },
        { name = "SANDBOX_INSTALLER_CONFIG", value = jsonencode(local.installer_config) },
      ]
    })
  }

  depends_on = [
    azapi_resource.install,
    azurerm_role_assignment.installer_cluster,
    azurerm_role_assignment.installer_tls,
    azurerm_role_assignment.installer_license,
    azurerm_role_assignment.installer_storage,
    azurerm_role_assignment.kubelet_checkpoints,
    azurerm_subnet_network_security_group_association.installer,
    azurerm_subnet_nat_gateway_association.installer,
    azurerm_kubernetes_cluster_node_pool.workers,
  ]
}

# Deployment scripts do not re-run an identical PUT. Deleting any earlier
# uninstall script first makes a retried destroy run the drain again. Destroy
# actions run in reverse dependency order, so this runs before the PUT above.
resource "azapi_resource_action" "uninstall_reset" {
  type        = "Microsoft.Resources/deploymentScripts@2023-08-01"
  resource_id = azapi_resource_action.uninstall.resource_id
  method      = "DELETE"
  when        = "destroy"
}
