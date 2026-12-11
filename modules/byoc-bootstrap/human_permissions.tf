# Human profiles are opt-in and separate from Deployment's workload authority.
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
      description = "Temporary resource-context ContainerLogV2 reads; assignments require a separate activation workflow."
      permissions = jsondecode(file("${path.module}/permissions/roles/human/diagnostics-logs.json")).permissions
    }
  }
  human_role_guids = {
    for key in keys(local.human_role_specs) : key => uuidv5("url", "${local.role_namespace}/human/${key}")
  }
  # Stable caller-supplied labels keep for_each keys known even if an existing
  # group ID comes from another Terraform resource's apply-time output.
  human_observer_grants = var.enable_human_permissions ? {
    for pair in setproduct(keys(var.observer_groups), keys(var.workload_resource_groups), ["observer-management", "observer-kubernetes"]) :
    "${pair[0]}/${pair[1]}/${pair[2]}" => {
      group    = pair[0]
      workload = pair[1]
      role     = pair[2]
    }
  } : {}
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
  scope              = local.workload_groups[each.value.workload].id
  role_definition_id = azurerm_role_definition.human[each.value.role].role_definition_resource_id
  principal_id       = lower(var.observer_groups[each.value.group])
  principal_type     = "Group"
}
