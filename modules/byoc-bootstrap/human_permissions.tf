# Install human role definitions separately from Deployment's workload grants.
# No Entra identities, federation, PIM schedules, or Diagnostics grants are made.
locals {
  human_role_specs = {
    observer-management = {
      description = "Standing platform metadata and metrics within enrolled workload groups."
      permissions = jsondecode(file("${path.module}/permissions/roles/human/observer-management.json")).permissions
    }
    observer-kubernetes = {
      description = "Standing AKS user connection configuration, topology metadata and CPU/memory metrics."
      permissions = jsondecode(file("${path.module}/permissions/roles/human/observer-kubernetes.json")).permissions
    }
    diagnostics-management = {
      description = "Temporary service configuration and recovery; assignments require a separate activation workflow."
      permissions = jsondecode(file("${path.module}/permissions/roles/human/diagnostics-management.json")).permissions
    }
    diagnostics-kubernetes = {
      description = "Temporary workload configuration, changes and exec; assignments require a separate activation workflow."
      permissions = jsondecode(file("${path.module}/permissions/roles/human/diagnostics-kubernetes.json")).permissions
    }
    diagnostics-logs = {
      description = "Temporary ContainerLogV2 table reads in an approved Log Analytics workspace; activation is separate."
      permissions = jsondecode(file("${path.module}/permissions/roles/human/diagnostics-logs.json")).permissions
    }
  }
  human_role_guids = {
    for key in keys(local.human_role_specs) : key => uuidv5("url", "${local.role_namespace}/human/${key}")
  }
  # Stable caller-supplied labels keep for_each keys known even if an existing
  # group ID comes from another Terraform resource's apply-time output.
  human_observer_grants = var.enable_human_permissions ? merge(
    {
      for pair in setproduct(keys(var.observer_groups), keys(var.workload_resource_groups)) :
      "${pair[0]}/${pair[1]}/observer-management" => {
        group  = pair[0]
        role   = "observer-management"
        scope  = local.workload_groups[pair[1]].id
        target = null
      }
    },
    {
      for pair in setproduct(keys(var.observer_groups), keys(var.observer_aks_clusters)) :
      "${pair[0]}/${pair[1]}/observer-kubernetes" => {
        group  = pair[0]
        role   = "observer-kubernetes"
        scope  = data.azapi_resource.observer_aks[pair[1]].resource_id
        target = pair[1]
      }
    }
  ) : {}
}

# Export only the authentication settings needed for this check. Use the same
# resource ID for the read and the assignment. No kubeconfig is requested.
data "azapi_resource" "observer_aks" {
  for_each    = var.enable_human_permissions ? var.observer_aks_clusters : {}
  type        = "Microsoft.ContainerService/managedClusters@2024-09-01"
  resource_id = "${local.workload_groups[each.value.plane].id}/providers/Microsoft.ContainerService/managedClusters/${each.value.name}"
  response_export_values = [
    "properties.aadProfile.managed",
    "properties.aadProfile.enableAzureRBAC",
    "properties.disableLocalAccounts",
    "properties.enableRBAC",
  ]
}

resource "azurerm_role_definition" "human" {
  for_each           = var.enable_human_permissions ? local.human_role_specs : {}
  role_definition_id = local.human_role_guids[each.key]
  name               = "bt-${var.binding_name}-${each.key}"
  scope              = local.subscription_scope
  description        = each.value.description

  dynamic "permissions" {
    for_each = each.value.permissions
    content {
      actions          = permissions.value.actions
      not_actions      = permissions.value.notActions
      data_actions     = permissions.value.dataActions
      not_data_actions = permissions.value.notDataActions
    }
  }

  # Definition updates require authority over every assignable scope. Including
  # bootstrap protects these definitions from ordinary workload role-authoring.
  # No human role is assigned at bootstrap or subscription scope by this module.
  assignable_scopes = concat([azurerm_resource_group.bootstrap.id], [for group in values(local.workload_groups) : group.id])

  # Install the named-role exclusions before exposing the new definitions to
  # workload delegation. This is a permission prerequisite, not a data reference.
  depends_on = [azurerm_role_assignment.runtime_assignments]
}

resource "azurerm_role_assignment" "human_observer" {
  for_each           = local.human_observer_grants
  name               = uuidv5("url", "${local.role_namespace}/human-observer/${each.key}")
  scope              = each.value.scope
  role_definition_id = azurerm_role_definition.human[each.value.role].role_definition_resource_id
  principal_id       = lower(var.observer_groups[each.value.group])
  principal_type     = "Group"

  lifecycle {
    precondition {
      condition = each.value.role != "observer-kubernetes" ? true : try(
        data.azapi_resource.observer_aks[each.value.target].output.properties.aadProfile.managed == true &&
        data.azapi_resource.observer_aks[each.value.target].output.properties.aadProfile.enableAzureRBAC == true &&
        data.azapi_resource.observer_aks[each.value.target].output.properties.disableLocalAccounts == true &&
        data.azapi_resource.observer_aks[each.value.target].output.properties.enableRBAC == true,
        false
      )
      error_message = "Standing Observer AKS access requires a verified managed-Entra cluster with Azure RBAC, Kubernetes RBAC and local accounts disabled."
    }
  }
}
