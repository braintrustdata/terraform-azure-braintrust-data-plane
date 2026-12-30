output "registration" {
  description = "Link these extensions to the Diagnostics Member policy. The token audience is distinct from the registration URI."
  value = {
    tenant_id               = data.azuread_client_config.customer.tenant_id
    diagnostics_group_id    = azuread_group.support["diagnostics"].object_id
    callback_resource_uri   = azuread_application_identifier_uri.callback.identifier_uri
    callback_token_audience = azuread_application.callback.client_id
    extensions = { for stage, extension in data.msgraph_resource.verified_extension : stage => {
      id       = extension.output.id
      endpoint = extension.output.endpoint
    } }
  }
}

output "support_configuration" {
  description = "Reviewed non-secret identifiers for Braintrust registration after delegation. No engineer assignment or activation."
  value = local.delegating ? {
    tenant_id       = data.azuread_client_config.customer.tenant_id
    catalog_id      = azuread_access_package_catalog_role_assignment.package_assignment_manager[0].catalog_id
    application_ids = { for name, app in azuread_service_principal.braintrust : name => app.client_id }
    packages = { for name, package in azuread_access_package.support : name => {
      package_id = package.id
      policy_id  = msgraph_resource.assignment_policy[name].output.id
      group_id   = azuread_group.support[name].object_id
    } }
    onboarding = {
      package_id = azuread_access_package.onboarding.id
      policy_id  = msgraph_resource.onboarding_policy.output.id
      role_id    = var.braintrust.enrollment_role_id
    }
    activation = {
      submission        = "native-pim"
      status_authority  = "microsoft-pim"
      group_id          = azuread_group.support["diagnostics"].object_id
      access_id         = "member"
      callback_audience = azuread_application.callback.client_id
      callback_uri      = azuread_application_identifier_uri.callback.identifier_uri
      extensions        = { for stage, extension in data.msgraph_resource.verified_extension : stage => extension.output.id }
    }
    mode               = var.activation.mode
    maximum_activation = azuread_group_role_management_policy.diagnostics.activation_rules[0].maximum_duration
  } : null
}

output "regional_support" {
  description = "Pass the full object to each regional bootstrap after verifying the groups, service principals and live access policy."
  value = local.delegating ? {
    tenant_id                = data.azuread_client_config.customer.tenant_id
    observer_group_id        = azuread_group.support["observer"].object_id
    diagnostics_group_id     = azuread_group.support["diagnostics"].object_id
    assignments_principal_id = azuread_service_principal.braintrust["assignments"].object_id
    enrollment_principal_id  = azuread_service_principal.braintrust["enrollment"].object_id
    callback_principal_id    = azuread_service_principal.callback.object_id
  } : null
}
