# The application objects are owned by Braintrust. Instantiate only the reviewed
# pair locally. Refuse adoption and check the publisher tenant before any grant.
resource "azuread_service_principal" "braintrust" {
  for_each = local.delegating ? {
    assignments = var.braintrust.assignments_client_id
    activation  = var.braintrust.activation_client_id
  } : {}
  client_id                    = each.value
  owners                       = var.owner_object_ids
  app_role_assignment_required = each.key == "activation"
  use_existing                 = false

  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = local.live_gate_matches
      error_message = "Current member policy must confirm the linked gate, two-hour duration, MFA, ticket, justification and customer approval mode before delegation."
    }
    postcondition {
      condition     = self.application_tenant_id == var.braintrust.tenant_id
      error_message = "Unexpected application publisher tenant."
    }
  }
}

# Assignment to the app allows sign-in. It does not grant delegated Graph consent.
resource "azuread_app_role_assignment" "interactive" {
  count               = local.delegating ? 1 : 0
  principal_object_id = azuread_group.support["observer"].object_id
  resource_object_id  = azuread_service_principal.braintrust["activation"].object_id
  app_role_id         = local.zero
  lifecycle { prevent_destroy = true }
}

resource "azuread_access_package_catalog_role_assignment" "package_assignment_manager" {
  count               = local.delegating ? 1 : 0
  catalog_id          = azuread_access_package_catalog.support.id
  principal_object_id = azuread_service_principal.braintrust["assignments"].object_id
  # Microsoft built-in Access package assignment manager.
  role_id = "e2182095-804a-4656-ae11-64734e9b7ae5"
  lifecycle {
    prevent_destroy = true
  }
  # The role references only the catalog and principal, yet can immediately
  # assign every package. Finish both policies and check delivery scopes first.
  depends_on = [
    data.msgraph_resource.assignment_policy_readback,
    azuread_access_package_resource_package_association.observer,
    data.msgraph_resource.diagnostics_package_roles,
  ]
}
