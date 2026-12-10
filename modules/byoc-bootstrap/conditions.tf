locals {
  protected_principals = setunion(
    toset([lower(azurerm_user_assigned_identity.deployment.principal_id)]),
    toset([for id in var.protected_principal_ids : lower(id)]),
    toset([for identity in azurerm_user_assigned_identity.assignment_controller : lower(identity.principal_id)]),
  )
  protected_principal_guids = join(", ", sort(tolist(local.protected_principals)))
}

locals {
  # The controller is a distinct trusted principal. Its code validates role
  # contents and ownership because Azure ABAC cannot inspect referenced roles.
  controller_assignment_condition = <<-CONDITION
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'}))
      OR
      (
        @Request[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
        AND @Request[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.protected_principal_guids}}
      )
    )
    AND
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'}))
      OR
      (
        @Resource[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
        AND @Resource[Microsoft.Authorization/roleAssignments:PrincipalId] ForAnyOfAllValues:GuidNotEquals {${local.protected_principal_guids}}
      )
    )
  CONDITION
}
