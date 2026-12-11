# Functional native package. Adversarial acceptance remains explicitly deferred.
locals {
  deployment_role_specs = {
    author = {
      actions = ["Microsoft.Authorization/roleDefinitions/read", "Microsoft.Authorization/roleDefinitions/write", "Microsoft.Authorization/roleDefinitions/delete"]
    }
    assignments = {
      actions = ["Microsoft.Authorization/roleDefinitions/read", "Microsoft.Authorization/roleAssignments/read", "Microsoft.Authorization/roleAssignments/write", "Microsoft.Authorization/roleAssignments/delete"]
    }
  }
  protected_principals = join(", ", sort(tolist(setunion(
    toset([lower(azurerm_user_assigned_identity.deployment.principal_id)]),
    toset([for id in var.protected_principal_ids : lower(id)]),
  ))))
  blocked_role_guids = join(", ", sort(concat([
    "8e3af657-a8ff-443c-a75c-2fe8c4bcb635", # Owner
    "18d7d88d-d35e-4fbf-a5c3-7773c20a72d9", # User Access Administrator
    "f58310d9-a9f6-439a-9e8d-f62e7b41a168", # RBAC Administrator
    uuidv5("url", "${local.role_namespace}/evidence-writer"),
  ], [for key in keys(local.deployment_role_specs) : uuidv5("url", "${local.role_namespace}/deployment-${key}")])))
  assignment_condition = <<-CONDITION
    ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (
      @Request[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
      AND @Request[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.protected_principals}}
      AND @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {${local.blocked_role_guids}}
    )) AND ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (
      @Resource[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
      AND @Resource[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.protected_principals}}
      AND @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAllValues:GuidNotEquals {${local.blocked_role_guids}}
    ))
  CONDITION
  workload_data_roles = {
    blobs      = "ba92f5b4-2d11-453d-a403-e96b0029c9fe"
    keys       = "14b46e9e-c2b7-41b4-b07b-48a6ebf60603"
    secrets    = "b86a8fe4-44ce-4948-aee5-eccb2c155cd7"
    kubernetes = "b1ff04bb-8a4e-4dc4-8eb5-8693973ce19b"
  }
  workload_data_grants = var.enable_deployment_permissions ? {
    for pair in setproduct(keys(local.workload_groups), keys(local.workload_data_roles)) :
    "${pair[0]}/${pair[1]}" => { workload = pair[0], role = local.workload_data_roles[pair[1]] }
  } : {}
}

resource "azurerm_role_definition" "deployment" {
  for_each           = var.enable_deployment_permissions ? local.deployment_role_specs : {}
  role_definition_id = uuidv5("url", "${local.role_namespace}/deployment-${each.key}")
  name               = "bt-${var.binding_name}-deployment-${each.key}"
  scope              = local.subscription_scope
  description        = "Native workload-scoped Deployment ${each.key}; security acceptance deferred."
  permissions {
    actions = each.value.actions
  }
  assignable_scopes = concat([azurerm_resource_group.bootstrap.id], [for group in values(local.workload_groups) : group.id])
}

resource "azurerm_role_assignment" "role_author" {
  for_each           = var.enable_deployment_permissions ? local.workload_groups : {}
  name               = uuidv5("url", "${local.role_namespace}/deployment-author/${each.key}")
  scope              = each.value.id
  role_definition_id = azurerm_role_definition.deployment["author"].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
  depends_on         = [azurerm_resource_group_policy_assignment.runtime_role_content]
}

resource "azurerm_role_assignment" "runtime_assignments" {
  for_each           = var.enable_deployment_permissions ? local.workload_groups : {}
  name               = uuidv5("url", "${local.role_namespace}/deployment-assignments/${each.key}")
  scope              = each.value.id
  role_definition_id = azurerm_role_definition.deployment["assignments"].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
  condition_version  = "2.0"
  condition          = local.assignment_condition
  depends_on         = [azurerm_resource_group_policy_assignment.runtime_role_content]
}

resource "azurerm_role_assignment" "workload_data" {
  for_each           = local.workload_data_grants
  name               = uuidv5("url", "${local.role_namespace}/deployment-data/${each.key}")
  scope              = local.workload_groups[each.value.workload].id
  role_definition_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/${each.value.role}"
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
}

# Blocks Authorization permissions and wildcard provider namespaces. Provider-
# specific wildcards (for example privateDnsZones/*) remain usable. This is not
# a complete privilege ceiling and has not passed the deferred security gate.
resource "azurerm_policy_definition" "runtime_role_content" {
  count        = var.enable_deployment_permissions ? 1 : 0
  name         = "bt-${var.binding_name}-runtime-role-content"
  policy_type  = "Custom"
  mode         = "All"
  display_name = "Braintrust runtime role Authorization guardrail"
  policy_rule = jsonencode({
    if = {
      allOf = [
        { field = "type", equals = "Microsoft.Authorization/roleDefinitions" },
        { anyOf = [for alias in ["actions", "dataActions"] : {
          count = {
            field = "Microsoft.Authorization/roleDefinitions/permissions[*].${alias}[*]"
            where = { anyOf = [
              { value = "[current()]", like = "Microsoft.Authorization/*" },
              { value = "[first(split(current(), '/'))]", contains = "*" },
            ] }
          }
          greater = 0
        }] },
      ]
    }
    then = { effect = "deny" }
  })
}

resource "azurerm_resource_group_policy_assignment" "runtime_role_content" {
  for_each             = var.enable_deployment_permissions ? local.workload_groups : {}
  name                 = "bt-${var.binding_name}-runtime-role-content"
  resource_group_id    = each.value.id
  policy_definition_id = azurerm_policy_definition.runtime_role_content[0].id
  enforce              = true
}
