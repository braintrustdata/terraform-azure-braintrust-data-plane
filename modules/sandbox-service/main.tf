# Sandbox Service on Azure: a dedicated private AKS cluster running Firecracker
# workers, mirroring the AWS module's dedicated EKS cluster
# (terraform-aws-braintrust-data-plane modules/sandbox-service).

data "azurerm_client_config" "current" {}

locals {
  common_tags = merge(var.custom_tags, {
    BraintrustDeploymentName = var.deployment_name
  })

  name_prefix  = replace(var.deployment_name, "_", "-")
  cluster_name = "${local.name_prefix}-sandbox"
  namespace    = "braintrust-sandbox"
  dns_zone     = "${local.name_prefix}.sandbox.internal"
  hostname     = "nodes.${local.dns_zone}"

  vnet_resource_group_name = coalesce(var.vnet_resource_group_name, var.resource_group_name)

  # Same published release metadata the AWS and GCP modules consume. Only the
  # image pins and chart URL are read from it.
  # Releases are published once, in us-east-1; the GCP module reads the same
  # bucket for its chart.
  artifact_bucket  = "braintrust-cf-us-east-1"
  release_template = yamldecode(data.http.release.response_body)
  release_helm_template = try(
    local.release_template.Outputs.SandboxServiceHelmValues.Value["Fn::Sub"][0],
    local.release_template.Outputs.SandboxServiceHelmValues.Value["Fn::Sub"],
  )
  release_helm_values = jsondecode(replace(local.release_helm_template, "/\\$\\{[^}]+\\}/", "null"))
  chart_url           = local.release_template.Outputs.SandboxServiceChartUrl.Value
  versions = {
    sandbox-service = local.release_helm_values.image
    sandbox-image   = local.release_helm_values.prewarmTemplates[0].image
  }

  installer_versions = jsondecode(file("${path.module}/installer/VERSIONS.json"))

  # The worker opens non-S3 checkpoint stores with object_store::parse_url
  # and no options, so on Azure it authenticates through IMDS as the node's
  # kubelet identity (identity.tf), as GKE workers use the node service account.
  checkpoint_store = "${azurerm_storage_account.checkpoints.primary_blob_endpoint}${azurerm_storage_container.checkpoints.name}/sandbox-filesystems"

  # The installer adds nodePrep and tlsRevision, and its Helm post-renderer
  # points node preparation at Azure local NVMe and gives external-dns its
  # Workload Identity (installer/installer.py).
  helm_values = {
    hostname            = local.hostname
    image               = local.versions["sandbox-service"]
    replicas            = 1
    filesystemRetention = true
    checkpointStore     = local.checkpoint_store
    workerEnv           = []
    # Loop Runtime only uses the worker Node API on EKS; nothing binds here.
    workerNodeReaderGroup = ""
    gitResources          = true
    # Pin the current pool so the controller drains workers left on a replaced
    # pool before Terraform deletes it (same as AWS).
    workerNodeSelector = { "kubernetes.azure.com/agentpool" = azurerm_kubernetes_cluster_node_pool.workers.name }
    controller = {
      env = [{ name = "SANDBOX_SERVICE_WORKER_DRAIN_TIMEOUT_SECONDS", value = "600" }]
    }
    env = [
      { name = "BRAINSTORE_LICENSE_KEY", valueFrom = { secretKeyRef = { name = "sandbox-telemetry", key = "license-key" } } },
      { name = "BRAINSTORE_CONTROL_PLANE_TELEMETRY", value = join(",", [var.monitoring_telemetry, "metrics", "traces"]) },
      { name = "BRAINSTORE_PULSE_OBSERVABILITY_ONLY", value = tostring(var.internal_observability_enabled) },
      { name = "BRAINTRUST_ENV", value = var.internal_observability_enabled ? var.internal_observability_env_name : "customer" },
    ]
    prewarmTemplates = [{
      image                = local.versions["sandbox-image"]
      resources            = { vcpu_count = 1, memory_mib = 2048 }
      mounts               = []
      durable_file_systems = []
      policy               = { networking = { type = "disabled" }, credentials = [] }
      default_workdir      = "/home/exo/workspace"
    }]
    externalDns = {
      enabled  = true
      provider = "azure-private-dns"
      extraArgs = [
        "--domain-filter=${local.dns_zone}",
        "--txt-owner-id=${local.cluster_name}",
      ]
      env = []
    }
    # AKS runs the cluster autoscaler itself (auto_scaling_enabled on the
    # worker pool), so the chart's bundled autoscaler stays off.
    nodeAutoscaler = {
      enabled = false
    }
  }
}

data "http" "release" {
  url = "https://${local.artifact_bucket}.s3.amazonaws.com/braintrust-${var.version_tag}.yaml"

  retry {
    attempts     = 5
    min_delay_ms = 500
    max_delay_ms = 5000
  }
  request_timeout_ms = 10000

  lifecycle {
    postcondition {
      condition     = self.status_code < 400
      error_message = "Failed to fetch Sandbox Service release ${var.version_tag} at ${self.url}: HTTP ${self.status_code}."
    }
    postcondition {
      condition = (
        can(yamldecode(self.response_body).Outputs.SandboxServiceChartUrl.Value) &&
        can(yamldecode(self.response_body).Outputs.SandboxServiceHelmValues.Value) &&
        can(regex("/sandbox-service/[0-9a-f]{64}/[^/]+\\.tgz$", yamldecode(self.response_body).Outputs.SandboxServiceChartUrl.Value))
      )
      error_message = "Release ${var.version_tag} does not publish the required Sandbox Service artifacts."
    }
  }
}

resource "azurerm_user_assigned_identity" "cluster" {
  name                = "${local.cluster_name}-identity"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

# Node identity, owned here so checkpoint access can be granted to it. It must
# stay the only identity on the node scale sets: workers request IMDS tokens
# without a client ID. Do not enable add-ons that attach node identities.
resource "azurerm_user_assigned_identity" "kubelet" {
  name                = "${local.cluster_name}-kubelet"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

resource "azurerm_role_assignment" "cluster_kubelet_operator" {
  scope                = azurerm_user_assigned_identity.kubelet.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.cluster.principal_id
  principal_type       = "ServicePrincipal"
}

# Entra ID + Azure RBAC only (no local accounts). Nodes stay in the VNet with
# no public addresses. The API server has a public endpoint, like the GKE
# worker cluster's IAM-authenticated DNS endpoint, so Terraform can create the
# installer Job from outside the VNet; it accepts Entra ID tokens only.
# api_authorized_ip_ranges limits it further.
resource "azurerm_kubernetes_cluster" "sandbox" {
  name                = local.cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = local.cluster_name
  kubernetes_version  = var.kubernetes_version
  sku_tier            = "Standard"

  private_cluster_enabled = false
  local_account_disabled  = true

  dynamic "api_server_access_profile" {
    for_each = length(var.api_authorized_ip_ranges) > 0 ? [1] : []
    content {
      # AKS also allows the cluster's own outbound IP, which the installer Job uses.
      authorized_ip_ranges = var.api_authorized_ip_ranges
    }
  }

  azure_active_directory_role_based_access_control {
    azure_rbac_enabled = true
    tenant_id          = data.azurerm_client_config.current.tenant_id
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cluster.id]
  }

  kubelet_identity {
    client_id                 = azurerm_user_assigned_identity.kubelet.client_id
    object_id                 = azurerm_user_assigned_identity.kubelet.principal_id
    user_assigned_identity_id = azurerm_user_assigned_identity.kubelet.id
  }

  # Node image upgrades reimage nodes, which would stop resident sandbox VMs.
  # Node images change only through worker pool replacement (kubernetes_version).
  node_os_upgrade_channel = "None"

  node_provisioning_profile {
    mode = "Manual"
  }

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_policy      = "cilium"
    network_data_plane  = "cilium"
    pod_cidr            = var.pod_cidr
    service_cidr        = var.service_cidr
    dns_service_ip      = cidrhost(var.service_cidr, 10)
    # TODO: switch to userDefinedRouting / NAT gateway if the customer routes
    # egress through a firewall.
    outbound_type = "loadBalancer"
  }

  # Single system node, like the AWS system node group: cluster DNS, the
  # worker controller, external-dns and the installer Job.
  default_node_pool {
    name                        = "system"
    vm_size                     = var.system_vm_size
    node_count                  = 1
    vnet_subnet_id              = azurerm_subnet.nodes.id
    orchestrator_version        = var.kubernetes_version
    temporary_name_for_rotation = "sysrotate"
    node_labels                 = { "braintrust.io/workload" = "sandbox-system" }

    node_network_profile {
      application_security_group_ids = [azurerm_application_security_group.system.id]
    }

    upgrade_settings {
      max_surge = "1"
    }
  }

  tags = local.common_tags

  depends_on = [
    azurerm_role_assignment.cluster_network,
    azurerm_role_assignment.cluster_kubelet_operator,
    azurerm_subnet_network_security_group_association.nodes,
  ]
}

# Worker pool names are limited to 12 characters, so a hash of the
# replacement-triggering settings makes the name unique per generation. That
# lets create_before_destroy bring up the new pool first; the installer then
# repoints the chart and the controller drains the old pool (same as AWS).
resource "random_id" "worker_pool" {
  byte_length = 4
  keepers = {
    vm_size            = var.worker_vm_size
    kubernetes_version = coalesce(var.kubernetes_version, "default")
    subnet_id          = azurerm_subnet.nodes.id
  }
}

resource "azurerm_kubernetes_cluster_node_pool" "workers" {
  name                  = "sbx${random_id.worker_pool.hex}"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.sandbox.id
  vm_size               = var.worker_vm_size
  vnet_subnet_id        = azurerm_subnet.nodes.id
  orchestrator_version  = var.kubernetes_version
  mode                  = "User"
  os_sku                = "Ubuntu"

  auto_scaling_enabled = true
  min_count            = var.worker_min_count
  max_count            = var.worker_max_count
  node_count           = var.worker_min_count

  # Keep the OS and kubelet on a managed disk so the local NVMe disks stay raw
  # for the worker's node preparation, which formats them as XFS at
  # /var/lib/braintrust-sandboxes and disables io_uring (AWS does both in EC2
  # user data, which AKS does not expose).
  os_disk_type      = "Managed"
  kubelet_disk_type = "OS"

  # The published chart selects and tolerates this label and taint.
  node_labels = { "braintrust.io/workload" = "sandbox-service" }
  node_taints = ["braintrust.io/sandbox=true:NoSchedule"]

  node_network_profile {
    application_security_group_ids = [azurerm_application_security_group.workers.id]
  }

  upgrade_settings {
    max_surge = "10%"
  }

  tags = merge(local.common_tags, { "braintrust:sandbox-vm-size" = var.worker_vm_size })

  lifecycle {
    create_before_destroy = true
    # AKS's cluster autoscaler owns the current node count.
    ignore_changes = [node_count]

    # Azure CNI Overlay gives each node a /24 of pod_cidr. A replacement pool
    # starts at worker_min_count beside the old one; add the system node and
    # one surge node.
    precondition {
      condition     = pow(2, 24 - tonumber(split("/", var.pod_cidr)[1])) >= var.worker_max_count + var.worker_min_count + 2
      error_message = "pod_cidr has too few /24 node blocks for worker_max_count. Use a larger pod_cidr or a smaller worker_max_count."
    }

    # Every node takes one address in the nodes subnet, and Azure reserves
    # five. Count the same nodes as above.
    precondition {
      condition     = pow(2, 32 - tonumber(split("/", var.nodes_subnet_cidr)[1])) - 5 >= var.worker_max_count + var.worker_min_count + 2
      error_message = "nodes_subnet_cidr has too few addresses for worker_max_count. Use a larger nodes subnet or a smaller worker_max_count."
    }
  }

  timeouts {
    create = "60m"
    update = "60m"
    delete = "60m"
  }
}

resource "azurerm_private_dns_zone" "sandbox" {
  name                = local.dns_zone
  resource_group_name = var.resource_group_name
  tags                = local.common_tags
}

# AzureRM 4 and 5 have incompatible VNet link schemas. Use the same ARM
# contract on both so even callers with sandboxing disabled can initialize.
resource "azapi_resource" "sandbox_dns_link" {
  type      = "Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01"
  name      = "${local.cluster_name}-link"
  parent_id = azurerm_private_dns_zone.sandbox.id
  location  = "global"
  tags      = local.common_tags
  body = {
    properties = {
      registrationEnabled = false
      virtualNetwork      = { id = var.vnet_id }
    }
  }
}
