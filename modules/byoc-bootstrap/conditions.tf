locals {
  # ABAC can inspect assignment role IDs and principals, not the permission
  # contents of an editable custom role. This is deliberately an experiment.
  allowed_role_guids = join(", ", sort([for id in var.runtime_role_definition_ids : lower(id)]))
  protected_principals = setunion(
    toset([lower(azurerm_user_assigned_identity.deployment.principal_id)]),
    toset([for id in var.protected_principal_ids : lower(id)]),
  )
  protected_principal_guids = join(", ", sort(tolist(local.protected_principals)))

  runtime_assignment_condition = <<-CONDITION
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'}))
      OR
      (
        @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.allowed_role_guids}}
        AND @Request[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
        AND @Request[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.protected_principal_guids}}
      )
    )
    AND
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'}))
      OR
      (
        @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.allowed_role_guids}}
        AND @Resource[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
        AND @Resource[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.protected_principal_guids}}
      )
    )
  CONDITION
}
