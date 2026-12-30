# Copy the reviewed regional_support output from the directory installation.
# One activation covers every target bound to this group, across regions.
variable "regional_support" {
  description = "Complete regional_support output from the directory installation. Includes the tenant, group and service principal object IDs."
  # Preserve all keys during conversion. A typed object would silently drop
  # a legacy activation principal supplied alongside the enrollment principal.
  type    = map(string)
  default = null

  validation {
    condition = var.regional_support == null ? true : toset(keys(var.regional_support)) == toset([
      "tenant_id", "observer_group_id", "diagnostics_group_id",
      "assignments_principal_id", "enrollment_principal_id", "callback_principal_id",
    ])
    error_message = "Use the complete current regional_support output. Review older applications separately and preserve retained principal IDs in protected_principal_ids."
  }

  validation {
    condition = var.regional_support == null ? true : try(
      var.enable_human_permissions && length(var.observer_groups) == 0 &&
      length(distinct(values(var.regional_support))) == 6 &&
      alltrue([for id in values(var.regional_support) :
        can(regex("^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$", id)) &&
        id != "00000000-0000-0000-0000-000000000000"
    ]), false)
    error_message = "Enable human permissions, leave observer_groups empty and supply distinct tenant, group and service principal object GUIDs from regional_support."
  }
}

variable "diagnostics_targets" {
  description = "Existing approved resources keyed by stable labels. Each grant persists on the PIM group. Only AKS requires an application namespace."
  type = map(object({
    plane     = string
    kind      = string
    name      = string
    namespace = optional(string)
  }))
  default  = {}
  nullable = false
  validation {
    condition = alltrue([for key, target in var.diagnostics_targets : try(
      var.regional_support != null &&
      can(regex("^[a-z][a-z0-9-]{0,48}$", key)) &&
      contains(keys(var.workload_resource_groups), target.plane) &&
      contains(keys(local.target_types), target.kind) &&
      can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$", target.name)) &&
      (target.kind == "aks" ? (
        can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", target.namespace)) &&
        !startswith(target.namespace, "kube-")
      ) : target.namespace == null), false)
    ])
    error_message = "Supply regional_support, an enrolled plane, supported kind and single resource name. Use an explicit application namespace only for AKS."
  }
  validation {
    condition     = length(distinct([for target in values(var.diagnostics_targets) : lower(jsonencode(target))])) == length(var.diagnostics_targets)
    error_message = "Each target may appear only once."
  }
}

locals {
  target_types = {
    postgres         = { path = "Microsoft.DBforPostgreSQL/flexibleServers", role = "diagnostics-management" }
    redis            = { path = "Microsoft.Cache/redis", role = "diagnostics-management" }
    redis_enterprise = { path = "Microsoft.Cache/redisEnterprise", role = "diagnostics-management" }
    front_door       = { path = "Microsoft.Cdn/profiles", role = "diagnostics-management" }
    aks              = { path = "Microsoft.ContainerService/managedClusters", role = "diagnostics-kubernetes" }
    dedicated_logs   = { path = "Microsoft.OperationalInsights/workspaces", role = "diagnostics-logs" }
  }
}

resource "azurerm_role_assignment" "diagnostics" {
  for_each = var.diagnostics_targets
  scope = join("", [
    module.byoc_bootstrap.workloads[each.value.plane].resource_group_id,
    "/providers/${local.target_types[each.value.kind].path}/${each.value.name}",
    each.value.kind == "aks" ? "/namespaces/${each.value.namespace}" : ""
  ])
  role_definition_id = module.byoc_bootstrap.human_access.roles[local.target_types[each.value.kind].role].role_definition_id
  principal_type     = "Group"
  principal_id       = var.regional_support.diagnostics_group_id
}

output "diagnostics_assignments" {
  description = "Standing group grants. PIM handles individual activation in the customer directory."
  value = { for key, grant in azurerm_role_assignment.diagnostics : key => {
    id                 = grant.id
    scope              = grant.scope
    principal_id       = grant.principal_id
    role_definition_id = grant.role_definition_id
  } }
}
