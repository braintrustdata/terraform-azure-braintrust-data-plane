locals {
  entitlement = "identityGovernance/entitlementManagement"
}

resource "msgraph_resource" "braintrust_organization" {
  count = var.existing_connected_organization_id == null ? 1 : 0
  url   = "${local.entitlement}/connectedOrganizations"
  body = {
    displayName = "Braintrust BYOC"
    description = "Only explicitly scoped packages. Never include in all configured organizations."
    state       = "proposed"
    identitySources = [{
      "@odata.type" = "#microsoft.graph.azureActiveDirectoryTenant"
      tenantId      = var.braintrust.tenant_id
      displayName   = "Braintrust"
    }]
  }
  response_export_values = { id = "id", state = "state", sources = "identitySources" }
  lifecycle {
    prevent_destroy = true
    postcondition {
      condition = try(
        self.output.state == "proposed" && one(self.output.sources).tenantId == var.braintrust.tenant_id,
        false
      )
      error_message = "Organization must be proposed with exactly the Braintrust tenant as its identity source."
    }
  }
}

data "msgraph_resource" "existing_braintrust_organization" {
  count                  = var.existing_connected_organization_id == null ? 0 : 1
  url                    = "${local.entitlement}/connectedOrganizations/${var.existing_connected_organization_id}"
  response_export_values = { id = "id", state = "state", sources = "identitySources" }
  lifecycle {
    postcondition {
      condition = try(
        self.output.id == var.existing_connected_organization_id &&
        self.output.state == "proposed" &&
        length(self.output.sources) == 1 &&
        one(self.output.sources)["@odata.type"] == "#microsoft.graph.azureActiveDirectoryTenant" &&
        one(self.output.sources).tenantId == var.braintrust.tenant_id,
        false
      )
      error_message = "Existing connected organization must be proposed with exactly the reviewed publisher tenant as its source. It remains independently owned."
    }
  }
}

locals {
  connected_organization_id = var.existing_connected_organization_id == null ? (
    msgraph_resource.braintrust_organization[0].output.id
  ) : data.msgraph_resource.existing_braintrust_organization[0].output.id
}

resource "azuread_access_package_catalog" "support" {
  display_name       = "Braintrust BYOC"
  description        = "Isolated support catalog. Never add unrelated packages or roles."
  published          = true
  externally_visible = true
  lifecycle { prevent_destroy = true }
}

resource "azuread_access_package" "support" {
  for_each     = azuread_group.support
  catalog_id   = azuread_access_package_catalog.support.id
  display_name = each.value.display_name
  description  = each.value.description
  hidden       = true
  lifecycle { prevent_destroy = true }
}

resource "azuread_access_package_resource_catalog_association" "support" {
  # Register Diagnostics after PIM exposes eligibility for the member role.
  for_each = {
    observer    = azuread_group.support["observer"].object_id
    diagnostics = azuread_group_role_management_policy.diagnostics.group_id
  }
  catalog_id             = azuread_access_package_catalog.support.id
  resource_origin_id     = each.value
  resource_origin_system = "AadGroup"
  lifecycle { prevent_destroy = true }
}

resource "azuread_access_package_resource_package_association" "observer" {
  access_package_id               = azuread_access_package.support["observer"].id
  catalog_resource_association_id = azuread_access_package_resource_catalog_association.support["observer"].id
  access_type                     = "Member"
  lifecycle { prevent_destroy = true }
}

locals {
  # The assignment manager needs explicit schedules to renew existing access.
  # The package lifetime is separate from the two-hour PIM activation limit.
  administrator_requests_only = {
    allowCustomAssignmentSchedule          = true
    enableTargetsToSelfAddAccess           = false
    enableTargetsToSelfUpdateAccess        = false
    enableTargetsToSelfRemoveAccess        = false
    enableOnBehalfRequestorsToAddAccess    = false
    enableOnBehalfRequestorsToUpdateAccess = false
    enableOnBehalfRequestorsToRemoveAccess = false
  }
}

# Graph v1 explicitly disables self and on-behalf requests. The target
# policy does not independently verify the workforce status of an engineer.
resource "msgraph_resource" "assignment_policy" {
  for_each      = azuread_access_package.support
  url           = "${local.entitlement}/assignmentPolicies"
  update_method = "PUT"
  body = {
    displayName        = "${each.value.display_name} - administrator assignments"
    description        = "Administrative assignment for approved Braintrust engineers."
    accessPackage      = { id = each.value.id }
    allowedTargetScope = "specificConnectedOrganizationUsers"
    specificAllowedTargets = [{
      "@odata.type"           = "#microsoft.graph.connectedOrganizationMembers"
      connectedOrganizationId = local.connected_organization_id
    }]
    expiration        = { type = "afterDuration", duration = "P90D" }
    requestorSettings = local.administrator_requests_only
    requestApprovalSettings = {
      isApprovalRequiredForAdd         = false
      isApprovalRequiredForUpdate      = false
      isRequestorJustificationRequired = false
      stages                           = []
    }
  }
  read_query_parameters  = { "$expand" = ["accessPackage"] }
  response_export_values = { id = "id", scope = "allowedTargetScope", targets = "specificAllowedTargets", requestors = "requestorSettings" }
  lifecycle { prevent_destroy = true }
}

# The Graph provider does not always populate response exports during the
# create-time postcondition. Read each newly created policy independently and
# qualify the effective scope before this catalog is delegated to the Braintrust assignment application.
data "msgraph_resource" "assignment_policy_readback" {
  for_each         = msgraph_resource.assignment_policy
  url              = "${local.entitlement}/assignmentPolicies/${each.value.output.id}"
  query_parameters = { "$expand" = ["accessPackage"] }
  response_export_values = {
    package_id = "accessPackage.id"
    expiration = "expiration"
    scope      = "allowedTargetScope"
    targets    = "specificAllowedTargets"
    requestors = "requestorSettings"
  }
  lifecycle {
    postcondition {
      condition = try(
        self.output.package_id == azuread_access_package.support[each.key].id &&
        self.output.expiration.type == "afterDuration" && self.output.expiration.duration == "P90D" &&
        self.output.scope == "specificConnectedOrganizationUsers" &&
        one(self.output.targets).connectedOrganizationId == local.connected_organization_id &&
        alltrue([for field, expected in local.administrator_requests_only :
          self.output.requestors[field] == expected
        ]),
        false
      )
      error_message = "Refuse assignments outside the Braintrust-only administrative policy."
    }
  }
}
