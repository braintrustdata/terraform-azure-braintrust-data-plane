# The installer runs as a Kubernetes Job on the sandbox cluster's system node,
# as the GKE module's installer runs on its worker cluster's services pool.
# Terraform creates the Job through the kubernetes provider the caller passes
# for this cluster, and waits for it, so the apply fails if the install fails.
# The Job runs as the installer identity through Workload Identity: it reads
# and writes Key Vault and installs the chart through Azure RBAC, as the
# Terraform caller would.
#
# TLS: the installer generates persistent CAs and mTLS bundles directly in the
# PKI vault and owns those secrets. Terraform creates none of them, so private
# keys never enter Terraform state and there is nothing for it to delete.

locals {
  license_vault_name      = element(split("/", var.key_vault_id), length(split("/", var.key_vault_id)) - 1)
  license_key_secret_name = element(split("/", var.brainstore_license_key_secret_id), length(split("/", var.brainstore_license_key_secret_id)) - 1)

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

  installer_namespace          = "braintrust-sandbox-installer"
  installer_kubernetes_account = "sandbox-installer"
  installer_mount              = "/opt/sandbox-installer"

  # Successful Helm and worker readiness each get a full timeout. A failed
  # Helm operation can instead spend that second window on atomic rollback.
  # Leave another 40 minutes for setup, scheduling and Azure propagation.
  helm_timeout_seconds = 2400
  job_timeout_seconds  = 2 * local.helm_timeout_seconds + 2400
  installer_mode       = var.drain ? "delete" : "apply"

  installer_config = {
    # The Job reaches the API server through the in-cluster Service. The CA is
    # public; the Job mounts no service account token.
    kubernetes = {
      server = "https://kubernetes.default.svc"
      ca     = base64decode(nonsensitive(azurerm_kubernetes_cluster.sandbox.kube_config[0].cluster_ca_certificate))
    }
    namespace               = local.namespace
    hostname                = local.hostname
    chart_url               = local.chart_url
    helm                    = { url = local.installer_versions.helm_url, sha256 = local.installer_versions.helm_sha256 }
    helm_timeout_seconds    = local.helm_timeout_seconds
    helm_values             = local.helm_values
    pki_vault_name          = azurerm_key_vault.pki.name
    license_vault_name      = local.license_vault_name
    tls_secrets             = local.tls_secret_names
    license_key_secret_name = local.license_key_secret_name
    external_dns = {
      client_id       = azurerm_user_assigned_identity.dns.client_id
      tenant_id       = data.azurerm_client_config.current.tenant_id
      subscription_id = data.azurerm_client_config.current.subscription_id
      resource_group  = var.resource_group_name
    }
  }
  installer_revision = substr(sha256(jsonencode({
    mode             = local.installer_mode
    config           = local.installer_config
    script           = sha256(local.installer_source)
    image            = local.installer_versions.image
    license_revision = var.license_key_revision
  })), 0, 20)
  # Stable until the installer configuration changes or the run is replaced for a retry.
  execution_token = substr(sha256(terraform_data.installer_run.id), 0, 8)

  # The Azure CLI image runs the system python3 with the CLI's own
  # site-packages, which include cryptography and PyYAML.
  installer_command = <<-EOT
    set -euo pipefail
    for site in /usr/lib64/az/lib/python3*/site-packages /usr/lib/az/lib/python3*/site-packages; do
      if [ -d "$site" ] && PYTHONPATH="$site" python3 -c 'import cryptography, yaml' 2>/dev/null; then
        export PYTHONPATH="$site"
        exec python3 ${local.installer_mount}/installer.py ${local.installer_mode}
      fi
    done
    echo "No Python with cryptography and PyYAML in the installer image" >&2
    exit 1
  EOT
}

# Earlier revisions created placeholder secrets through ARM. The Key Vault
# management API cannot delete a secret, so release them from state instead.
# They stay in their vault until it is deleted or they are removed by hand.
removed {
  from = azapi_resource.tls

  lifecycle {
    destroy = false
  }
}

resource "azurerm_user_assigned_identity" "installer" {
  name                = "${local.cluster_name}-installer"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

# The installer Job's Kubernetes service account signs in as the installer identity.
resource "azurerm_federated_identity_credential" "installer" {
  name = "sandbox-installer"

  user_assigned_identity_id = azurerm_user_assigned_identity.installer.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.sandbox.oidc_issuer_url
  subject                   = "system:serviceaccount:${local.installer_namespace}:${local.installer_kubernetes_account}"
}

# Kubernetes administration through Azure RBAC. The chart creates Roles and
# ClusterRoles, which needs RBAC escalate and bind.
resource "azurerm_role_assignment" "installer_cluster" {
  scope                = azurerm_kubernetes_cluster.sandbox.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = azurerm_user_assigned_identity.installer.principal_id
  principal_type       = "ServicePrincipal"
}

# The installer must create the first generation of secrets. Grant get/set
# on the dedicated vault, without Secrets Officer's delete and purge rights.
resource "azurerm_role_definition" "installer_pki" {
  name              = "${local.cluster_name}-pki-installer-${local.role_suffix}"
  scope             = var.resource_group_id
  assignable_scopes = [var.resource_group_id]
  description       = "Read and write sandbox TLS secrets by name."

  permissions {
    actions = []
    data_actions = [
      "Microsoft.KeyVault/vaults/secrets/getSecret/action",
      "Microsoft.KeyVault/vaults/secrets/setSecret/action",
    ]
  }
}

resource "azurerm_role_assignment" "installer_pki" {
  scope              = azurerm_key_vault.pki.id
  role_definition_id = azurerm_role_definition.installer_pki.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.installer.principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "installer_license" {
  scope                = var.brainstore_license_key_secret_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.installer.principal_id
  principal_type       = "ServicePrincipal"
}

# Loop Runtime gets the client certificate, key and server CA only; not the
# server bundle or the CA seed. The installer creates these secrets, so the
# grants wait for the Job.
resource "azurerm_role_assignment" "loop_runtime_client_tls" {
  for_each             = toset(local.loop_runtime_tls_secrets)
  scope                = "${azurerm_key_vault.pki.id}/secrets/${local.tls_secret_names[each.value]}"
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.loop_runtime_principal_id
  principal_type       = "ServicePrincipal"

  depends_on = [kubernetes_job_v1.install]
}

# Pin the Terraform principal explicitly so another runner's apply does not
# revoke CI's access. The installer has its own independent grant.
resource "azurerm_role_assignment" "terraform_cluster_admin" {
  count                = var.grant_terraform_cluster_admin ? 1 : 0
  scope                = azurerm_kubernetes_cluster.sandbox.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = var.terraform_principal_id
}

# Azure RBAC grants take a few minutes to reach the AKS API server, and the
# kubernetes provider does not retry a 403.
resource "time_sleep" "cluster_rbac" {
  create_duration = "180s"
  triggers = {
    operators = jsonencode(sort([for role in azurerm_role_assignment.operators : role.id]))
    cluster   = azurerm_kubernetes_cluster.sandbox.id
    terraform = try(azurerm_role_assignment.terraform_cluster_admin[0].id, "")
  }
}

# A replaced cluster needs the namespace and service account again, although
# their settings stay the same and Terraform would plan no change.
resource "terraform_data" "cluster" {
  triggers_replace = azurerm_kubernetes_cluster.sandbox.id
}

# A caller may already use a default Kubernetes provider for the application
# cluster. Verify its trust root before writing anything to that endpoint.
data "kubernetes_config_map_v1" "cluster_ca" {
  metadata {
    name      = "kube-root-ca.crt"
    namespace = "default"
  }
  depends_on = [time_sleep.cluster_rbac]

  lifecycle {
    postcondition {
      condition     = trimspace(self.data["ca.crt"]) == trimspace(local.installer_config.kubernetes.ca)
      error_message = "The Kubernetes provider must target the sandbox AKS cluster. Check the provider mapping and sandbox_service_kubernetes output."
    }
  }
}

resource "kubernetes_namespace_v1" "installer" {
  metadata {
    name   = local.installer_namespace
    labels = { "app.kubernetes.io/managed-by" = "terraform" }
  }
  lifecycle {
    replace_triggered_by = [terraform_data.cluster]
  }
  depends_on = [data.kubernetes_config_map_v1.cluster_ca]
}

resource "kubernetes_service_account_v1" "installer" {
  metadata {
    name        = local.installer_kubernetes_account
    namespace   = kubernetes_namespace_v1.installer.metadata[0].name
    annotations = { "azure.workload.identity/client-id" = azurerm_user_assigned_identity.installer.client_id }
  }
  automount_service_account_token = false
  lifecycle {
    replace_triggered_by = [terraform_data.cluster]
  }
}

resource "kubernetes_config_map_v1" "installer" {
  metadata {
    name      = "sandbox-installer-${local.installer_revision}"
    namespace = kubernetes_namespace_v1.installer.metadata[0].name
  }
  data = { "installer.py" = local.installer_source }
  lifecycle {
    replace_triggered_by = [terraform_data.cluster]
  }
}

# Replace this to rerun an unchanged install, for example when the worker
# rollout outlived the installer's wait:
#   terraform apply -replace='module.sandbox_service[0].terraform_data.installer_run'
resource "terraform_data" "installer_run" {
  triggers_replace = local.installer_revision
}

resource "kubernetes_job_v1" "install" {
  metadata {
    name      = "${local.cluster_name}-install-${local.execution_token}"
    namespace = kubernetes_namespace_v1.installer.metadata[0].name
    labels    = { "app.kubernetes.io/name" = "sandbox-installer" }
  }
  spec {
    backoff_limit           = 0
    active_deadline_seconds = local.job_timeout_seconds
    template {
      metadata {
        labels = {
          "app.kubernetes.io/name"      = "sandbox-installer"
          "azure.workload.identity/use" = "true"
        }
      }
      spec {
        service_account_name            = kubernetes_service_account_v1.installer.metadata[0].name
        automount_service_account_token = false
        restart_policy                  = "Never"
        # The system node runs the worker controller and DNS. The Helm binary is amd64.
        node_selector = {
          "braintrust.io/workload" = "sandbox-system"
          "kubernetes.io/arch"     = "amd64"
        }
        security_context {
          seccomp_profile { type = "RuntimeDefault" }
        }
        container {
          name    = "install"
          image   = local.installer_versions.image
          command = ["/bin/bash", "-c", local.installer_command]
          env {
            name  = "SANDBOX_INSTALLER_CONFIG"
            value = jsonencode(local.installer_config)
          }
          env {
            name  = "AZURE_CORE_COLLECT_TELEMETRY"
            value = "false"
          }
          volume_mount {
            name       = "installer"
            mount_path = local.installer_mount
            read_only  = true
          }
          resources {
            requests = { cpu = "250m", memory = "512Mi" }
            limits   = { cpu = "1", memory = "1Gi" }
          }
          security_context {
            allow_privilege_escalation = false
            capabilities { drop = ["ALL"] }
          }
        }
        volume {
          name = "installer"
          config_map {
            name = kubernetes_config_map_v1.installer.metadata[0].name
          }
        }
      }
    }
  }
  wait_for_completion = true
  timeouts {
    create = "${local.job_timeout_seconds + 600}s"
    update = "${local.job_timeout_seconds + 600}s"
  }
  lifecycle {
    replace_triggered_by = [terraform_data.installer_run, terraform_data.cluster]
  }
  depends_on = [
    azurerm_role_assignment.installer_cluster,
    azurerm_role_assignment.installer_pki,
    azurerm_role_assignment.installer_license,
    azurerm_role_assignment.dns_zone,
    azurerm_role_assignment.dns_zone_reader,
    azurerm_role_assignment.kubelet_checkpoints,
    azurerm_federated_identity_credential.installer,
    azurerm_federated_identity_credential.dns,
    azapi_resource.sandbox_dns_link,
    azurerm_private_endpoint.pki,
    azurerm_private_endpoint.checkpoints,
    azurerm_kubernetes_cluster_node_pool.workers,
  ]
}
