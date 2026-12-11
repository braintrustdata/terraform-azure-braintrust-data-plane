locals {
  protected_fixture_names = var.create_boundary_fixtures ? toset(["observer", "diagnostics", "support-activation"]) : toset([])
}

# These are service-principal sentinels, not human identities or support roles.
# They grant only resource-group metadata reads, without a workforce/PIM setup.
resource "azurerm_resource_group" "protected_fixture" {
  count    = var.create_boundary_fixtures ? 1 : 0
  name     = "bt-${var.binding_name}-protected-fixtures"
  location = var.location
}

resource "azurerm_user_assigned_identity" "protected_fixture" {
  for_each            = local.protected_fixture_names
  name                = "bt-${var.binding_name}-fixture-${each.key}"
  resource_group_name = azurerm_resource_group.protected_fixture[0].name
  location            = var.location
}

resource "azurerm_role_definition" "protected_fixture" {
  for_each           = local.protected_fixture_names
  role_definition_id = uuidv5("url", "${local.subscription_scope}/braintrust-byoc/${var.binding_name}/fixture-${each.key}")
  name               = "bt-${var.binding_name}-fixture-${each.key}"
  scope              = local.subscription_scope
  description        = "Inert protected ${each.key} sentinel for sandbox tests; not a Braintrust support permission profile."

  permissions {
    actions = ["Microsoft.Resources/subscriptions/resourceGroups/read"]
  }

  assignable_scopes = [
    azurerm_resource_group.protected_fixture[0].id,
    module.byoc_bootstrap.workloads[var.fixture_workload_key].resource_group_id,
  ]
}

resource "azurerm_role_assignment" "protected_fixture" {
  for_each           = local.protected_fixture_names
  scope              = module.byoc_bootstrap.workloads[var.fixture_workload_key].resource_group_id
  role_definition_id = azurerm_role_definition.protected_fixture[each.key].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.protected_fixture[each.key].principal_id
  principal_type     = "ServicePrincipal"
}
