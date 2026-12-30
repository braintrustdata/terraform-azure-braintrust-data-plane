# AzureAD 3.10 supports only active Member and Owner package associations.
# Discover the real ID in this catalog. Never synthesize it from the group ID.
data "msgraph_resource" "diagnostics_catalog_resource" {
  url = "${local.entitlement}/catalogs/${azuread_access_package_catalog.support.id}/resources"
  query_parameters = {
    "$filter" = ["originId eq '${azuread_access_package_resource_catalog_association.support["diagnostics"].resource_origin_id}'"]
    "$expand" = ["scopes"]
  }
  response_export_values = { resources = "value" }
  lifecycle {
    postcondition {
      condition = try(
        one(self.output.resources).originSystem == "AadGroup" &&
        one(self.output.resources).originId == azuread_group.support["diagnostics"].object_id,
        false
      )
      error_message = "Expected exactly the new Diagnostics group in this catalog."
    }
  }
}

locals {
  diagnostics_resource = one(data.msgraph_resource.diagnostics_catalog_resource.output.resources)
}

data "msgraph_resource" "diagnostics_catalog_roles" {
  url = "${local.entitlement}/catalogs/${azuread_access_package_catalog.support.id}/resourceRoles"
  query_parameters = {
    "$filter" = ["(originSystem eq 'AadGroup' and resource/id eq '${local.diagnostics_resource.id}')"]
    "$expand" = ["resource"]
  }
  response_export_values = { roles = "value" }
}

locals {
  # Match by origin ID first. A second copy must fail even if its label differs.
  eligible_member_id = "EligibleMember_${azuread_group.support["diagnostics"].object_id}"
  eligible_roles = [
    for role in data.msgraph_resource.diagnostics_catalog_roles.output.roles : role
    if role.originId == local.eligible_member_id
  ]
  eligible_role = try(one(local.eligible_roles), null)

  # Use the catalog's root scope for this group only.
  group_scopes = [
    for scope in local.diagnostics_resource.scopes : scope
    if scope.isRootScope && scope.originSystem == "AadGroup" && scope.originId == local.diagnostics_resource.originId
  ]
  root_scope = try(one(local.group_scopes), null)

  diagnostic_roles_url = "${local.entitlement}/accessPackages/${azuread_access_package.support["diagnostics"].id}/resourceRoleScopes"
}

# Create-only association. A missing or modified scope must stop the run.
resource "msgraph_resource_action" "diagnostics_eligibility" {
  count        = local.integrating ? 1 : 0
  resource_url = local.diagnostic_roles_url
  method       = "POST"
  body = {
    role = {
      displayName  = try(local.eligible_role.displayName, null)
      originSystem = "AadGroup"
      originId     = try(local.eligible_role.originId, null)
      resource = {
        id           = local.diagnostics_resource.id
        originId     = local.diagnostics_resource.originId
        originSystem = "AadGroup"
      }
    }
    scope = local.root_scope
  }
  response_export_values = { id = "id" }
  lifecycle {
    prevent_destroy = true
    precondition {
      condition = try(
        local.eligible_role.originSystem == "AadGroup" &&
        local.eligible_role.resource.id == local.diagnostics_resource.id &&
        replace(lower(local.eligible_role.displayName), "/[ _-]/", "") == "eligiblemember",
        false
      )
      error_message = "Expected one Eligible Member role for the Diagnostics group. Active membership is never a fallback."
    }
    precondition {
      condition     = local.root_scope != null
      error_message = "Expected one root scope for the Diagnostics group."
    }
    precondition {
      condition     = local.live_gate_matches
      error_message = "Verify the Diagnostics Member policy and required incident checks before enabling eligibility."
    }
  }
}

data "msgraph_resource" "diagnostics_package_roles" {
  count                  = local.integrating ? 1 : 0
  url                    = trimsuffix(msgraph_resource_action.diagnostics_eligibility[0].resource_url, "/resourceRoleScopes")
  query_parameters       = { "$expand" = ["resourceRoleScopes($expand=role,scope)"] }
  response_export_values = { grants = "resourceRoleScopes" }
  lifecycle {
    postcondition {
      condition = try(
        one(self.output.grants).id == msgraph_resource_action.diagnostics_eligibility[0].output.id &&
        one(self.output.grants).role.originId == local.eligible_role.originId &&
        one(self.output.grants).scope.originId == azuread_group.support["diagnostics"].object_id &&
        one(self.output.grants).scope.isRootScope,
        false
      )
      error_message = "Diagnostics must deliver exactly the reviewed PIM eligibility on this group."
    }
  }
}
