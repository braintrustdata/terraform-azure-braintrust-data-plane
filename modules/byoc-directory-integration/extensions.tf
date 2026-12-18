locals {
  callbacks = merge(
    { preApproval = "https://${var.braintrust.callback_host}/pim/callback" },
    local.customer_approval ? { postApproval = "https://${var.braintrust.callback_host}/pim/postapproval" } : {}
  )
}

resource "azuread_application" "callback" {
  display_name            = "Braintrust BYOC - PIM authorization callback"
  sign_in_audience        = "AzureADMyOrg"
  prevent_duplicate_names = true
  owners                  = var.owner_object_ids
  api { requested_access_token_version = 2 }
  lifecycle {
    # The separate URI resource contains the client ID of this application.
    ignore_changes  = [identifier_uris]
    prevent_destroy = true
  }
}

resource "azuread_application_identifier_uri" "callback" {
  application_id = azuread_application.callback.id
  identifier_uri = "api://${var.braintrust.callback_host}/${azuread_application.callback.client_id}"
  lifecycle { prevent_destroy = true }
}

# PIM resolves the audience through the local enterprise application. Create
# it after the URI so servicePrincipalNames includes the exact callback URI.
resource "azuread_service_principal" "callback" {
  client_id    = azuread_application.callback.client_id
  owners       = var.owner_object_ids
  use_existing = false
  depends_on   = [azuread_application_identifier_uri.callback]
  lifecycle {
    prevent_destroy = true
    postcondition {
      condition     = contains(self.service_principal_names, azuread_application_identifier_uri.callback.identifier_uri)
      error_message = "The callback audience must appear in the enterprise application's service principal names."
    }
  }
}

resource "msgraph_resource" "incident_check" {
  for_each    = local.callbacks
  api_version = "v1.0"
  url         = "identityGovernance/privilegedAccess/customExtensions"
  # The audience must resolve to the local enterprise application before PIM registration.
  depends_on = [azuread_service_principal.callback]
  body = {
    "@odata.type" = "#microsoft.graph.roleManagementCustomCalloutExtension"
    id            = uuidv5("url", "${each.value}#${azuread_application.callback.client_id}")
    displayName   = "Braintrust BYOC - Diagnostics ${each.key}"
    description   = "Evaluates Diagnostics activation requests against Braintrust incident authorization."
    type          = each.key
    resourceType  = "entraGroups"
    isEnabled     = true
    endpointConfiguration = {
      "@odata.type" = "#microsoft.graph.httpRequestEndpoint"
      targetUrl     = each.value
    }
    authenticationConfiguration = {
      "@odata.type" = "#microsoft.graph.azureAdTokenAuthentication"
      resourceId    = azuread_application_identifier_uri.callback.identifier_uri
    }
    clientConfiguration = {
      "@odata.type"         = "#microsoft.graph.customExtensionClientConfiguration"
      timeoutInMilliseconds = 10000
      maximumRetries        = 2
    }
    customAttributes = []
  }
  response_export_values = { id = "id" }
  lifecycle { prevent_destroy = true }
}

data "msgraph_resource" "verified_extension" {
  for_each    = msgraph_resource.incident_check
  api_version = "v1.0"
  url         = "identityGovernance/privilegedAccess/customExtensions/${each.value.output.id}"
  response_export_values = {
    id       = "id"
    enabled  = "isEnabled"
    stage    = "type"
    resource = "resourceType"
    audience = "authenticationConfiguration.resourceId"
    endpoint = "endpointConfiguration.targetUrl"
  }
  lifecycle {
    postcondition {
      condition = try(
        self.output.id == each.value.output.id &&
        self.output.enabled && self.output.resource == "entraGroups" &&
        self.output.audience == azuread_application_identifier_uri.callback.identifier_uri &&
        self.output.stage == each.key && self.output.endpoint == local.callbacks[each.key],
        false
      )
      error_message = "Review the PIM extension resource, audience, stage, endpoint and enabled status."
    }
  }
}
