# Enrollment is sign-in only. The assignment manager receives its catalog role
# only after the Member policy and all package grants pass independent readback.
resource "azuread_service_principal" "braintrust" {
  for_each = merge(
    { enrollment = var.braintrust.enrollment_client_id },
    local.delegating ? { assignments = var.braintrust.assignments_client_id } : {}
  )
  client_id                    = each.value
  owners                       = var.owner_object_ids
  app_role_assignment_required = each.key == "enrollment"
  tags                         = each.key == "enrollment" ? ["WindowsAzureActiveDirectoryIntegratedApp"] : []
  use_existing                 = false

  lifecycle {
    prevent_destroy = true
    postcondition {
      condition     = self.application_tenant_id == var.braintrust.tenant_id
      error_message = "Unexpected application publisher tenant."
    }
    postcondition {
      condition = each.key != "enrollment" || try(
        self.account_enabled && self.app_role_assignment_required &&
        length([for role in self.app_roles : role if
          role.id == var.braintrust.enrollment_role_id && role.value == "Enroll" && role.enabled &&
          toset(role.allowed_member_types) == toset(["User"])
        ]) == 1,
        false
      )
      error_message = "The enrollment application must expose the reviewed Enroll role."
    }
  }
}

data "azuread_service_principal" "graph" {
  client_id = "00000003-0000-0000-c000-000000000000"
}

# App-specific sign-in consent. No scheduling, group or directory Graph scope.
# Assignment remains required and is delivered only by the temporary package.
resource "azuread_service_principal_delegated_permission_grant" "enrollment_signin" {
  service_principal_object_id          = azuread_service_principal.braintrust["enrollment"].object_id
  resource_service_principal_object_id = data.azuread_service_principal.graph.object_id
  claim_values                         = ["openid", "profile"]
  lifecycle { prevent_destroy = true }
}

resource "azuread_access_package_catalog_role_assignment" "package_assignment_manager" {
  count               = local.delegating ? 1 : 0
  catalog_id          = azuread_access_package_catalog.support.id
  principal_object_id = azuread_service_principal.braintrust["assignments"].object_id
  role_id             = "e2182095-804a-4656-ae11-64734e9b7ae5"
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = local.live_gate_matches
      error_message = "Verify both the Member policy and the required incident checks before catalog delegation."
    }
  }
  # This role can assign every package in the catalog immediately. Its own
  # arguments cannot express completion of those package security prerequisites.
  depends_on = [
    data.msgraph_resource.assignment_policy_readback,
    azuread_access_package_resource_package_association.observer,
    data.msgraph_resource.diagnostics_package_roles,
    data.msgraph_resource.onboarding_readback,
    azuread_service_principal_delegated_permission_grant.enrollment_signin,
  ]
}
