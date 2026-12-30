# First use grants only the Enroll application role. Standing Observer follows
# a successful linked identity proof in the Braintrust enrollment workflow.
resource "azuread_access_package_resource_catalog_association" "enrollment" {
  catalog_id             = azuread_access_package_catalog.support.id
  resource_origin_id     = azuread_service_principal.braintrust["enrollment"].object_id
  resource_origin_system = "AadApplication"
  lifecycle { prevent_destroy = true }
}

resource "azuread_access_package" "onboarding" {
  catalog_id   = azuread_access_package_resource_catalog_association.enrollment.catalog_id
  display_name = "Braintrust BYOC - engineer verification"
  description  = "Temporary Enroll application access. No Observer, Diagnostics or Azure workload grant."
  hidden       = true
  lifecycle { prevent_destroy = true }
}

data "msgraph_resource" "enrollment_resource" {
  url = "${local.entitlement}/catalogs/${azuread_access_package_resource_catalog_association.enrollment.catalog_id}/resources"
  query_parameters = {
    "$filter" = ["originId eq '${azuread_service_principal.braintrust["enrollment"].object_id}'"]
    "$expand" = ["scopes"]
  }
  response_export_values = { resources = "value" }
}

data "msgraph_resource" "enrollment_catalog_roles" {
  url = "${local.entitlement}/catalogs/${azuread_access_package_resource_catalog_association.enrollment.catalog_id}/resourceRoles"
  query_parameters = {
    "$filter" = ["(originSystem eq 'AadApplication' and resource/id eq '${local.enrollment_resource.id}')"]
    "$expand" = ["resource"]
  }
  response_export_values = { roles = "value" }
}

locals {
  enrollment_resource = try(one(data.msgraph_resource.enrollment_resource.output.resources), null)
  enrollment_roles = try([for role in data.msgraph_resource.enrollment_catalog_roles.output.roles : role
    if role.originId == var.braintrust.enrollment_role_id
  ], [])
  enrollment_role = try(one(local.enrollment_roles), null)
  enrollment_scopes = try([for scope in local.enrollment_resource.scopes : scope
    if scope.isRootScope && scope.originId == azuread_service_principal.braintrust["enrollment"].object_id && scope.originSystem == "AadApplication"
  ], [])
  enrollment_scope = try(one(local.enrollment_scopes), null)
  enrollment_matches = try(
    local.enrollment_resource.originSystem == "AadApplication" &&
    local.enrollment_resource.originId == azuread_service_principal.braintrust["enrollment"].object_id &&
    local.enrollment_role.originSystem == "AadApplication" &&
    local.enrollment_role.originId == var.braintrust.enrollment_role_id &&
    local.enrollment_role.resource.id == local.enrollment_resource.id &&
    local.enrollment_scope != null,
    false
  )
}

# Graph supports list/POST here, but individual GET returns 404. Use a
# create-only action and independently verify the package before delegation.
resource "msgraph_resource_action" "onboarding_role" {
  count        = var.existing_enrollment_role_scope_id == null ? 1 : 0
  resource_url = "${local.entitlement}/accessPackages/${azuread_access_package.onboarding.id}/resourceRoleScopes"
  method       = "POST"
  body = {
    role = {
      displayName  = try(local.enrollment_role.displayName, null)
      originId     = var.braintrust.enrollment_role_id
      originSystem = "AadApplication"
      resource = {
        id           = try(local.enrollment_resource.id, null)
        originId     = azuread_service_principal.braintrust["enrollment"].object_id
        originSystem = "AadApplication"
      }
    }
    scope = local.enrollment_scope
  }
  response_export_values = { id = "id" }
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = local.enrollment_matches
      error_message = "Expected exactly the reviewed Enroll role and application root scope. No support role is a fallback."
    }
  }
}

locals {
  enrollment_role_scope_id = var.existing_enrollment_role_scope_id == null ? (
    msgraph_resource_action.onboarding_role[0].output.id
  ) : var.existing_enrollment_role_scope_id
}

resource "msgraph_resource" "onboarding_policy" {
  url           = "${local.entitlement}/assignmentPolicies"
  update_method = "PUT"
  body = {
    displayName        = "Braintrust BYOC - temporary engineer verification"
    description        = "Administrative first-use verification for Braintrust engineers."
    accessPackage      = { id = azuread_access_package.onboarding.id }
    allowedTargetScope = "specificConnectedOrganizationUsers"
    specificAllowedTargets = [{
      "@odata.type"           = "#microsoft.graph.connectedOrganizationMembers"
      connectedOrganizationId = local.connected_organization_id
    }]
    expiration = { type = "afterDuration", duration = "PT1H" }
    requestorSettings = merge(local.administrator_requests_only, {
      enableTargetsToSelfRemoveAccess = true
    })
    requestApprovalSettings = {
      isApprovalRequiredForAdd         = false
      isApprovalRequiredForUpdate      = false
      isRequestorJustificationRequired = false
      stages                           = []
    }
  }
  response_export_values = { id = "id" }
  lifecycle { prevent_destroy = true }
}

data "msgraph_resource" "onboarding_readback" {
  url                    = "${local.entitlement}/accessPackages/${azuread_access_package.onboarding.id}"
  query_parameters       = { "$expand" = ["resourceRoleScopes($expand=role,scope)", "assignmentPolicies"] }
  response_export_values = { grants = "resourceRoleScopes", policies = "assignmentPolicies" }
  # The package ID alone does not express completion of its role and policy.
  depends_on = [msgraph_resource_action.onboarding_role, msgraph_resource.onboarding_policy]
  lifecycle {
    postcondition {
      condition = try(
        one(self.output.grants).id == local.enrollment_role_scope_id &&
        one(self.output.grants).role.originId == var.braintrust.enrollment_role_id &&
        one(self.output.grants).role.originSystem == "AadApplication" &&
        one(self.output.grants).scope.originId == azuread_service_principal.braintrust["enrollment"].object_id &&
        one(self.output.grants).scope.isRootScope &&
        one(self.output.policies).id == msgraph_resource.onboarding_policy.output.id &&
        one(self.output.policies).expiration.type == "afterDuration" &&
        one(self.output.policies).expiration.duration == "PT1H" &&
        one(self.output.policies).allowedTargetScope == "specificConnectedOrganizationUsers" &&
        one(one(self.output.policies).specificAllowedTargets).connectedOrganizationId == local.connected_organization_id &&
        alltrue([for field, expected in merge(local.administrator_requests_only, { enableTargetsToSelfRemoveAccess = true }) :
          one(self.output.policies).requestorSettings[field] == expected
        ]),
        false
      )
      error_message = "Onboarding must contain only Enroll, one bounded Braintrust-only administrative policy and no workload access."
    }
  }
}
