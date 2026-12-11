data "azurerm_client_config" "current" {}

locals {
  subscription_scope = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"
  role_namespace     = "${local.subscription_scope}/braintrust-byoc/${var.binding_name}"
  tags = merge(var.tags, {
    BraintrustDeploymentBinding = var.binding_name
    BraintrustIAMOwner          = "bootstrap"
  })

  contributor_role_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c"
  blob_contributor_id = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/ba92f5b4-2d11-453d-a403-e96b0029c9fe"
}

# Bootstrap and workload administration are deliberately separate scopes.
resource "azurerm_resource_group" "bootstrap" {
  name     = "bt-${var.binding_name}-bootstrap"
  location = var.location
  tags     = local.tags
}

locals {
  workload_names = {
    for key, group in var.workload_resource_groups : key => coalesce(group.name,
    key == "default" ? "bt-${var.binding_name}-workload" : "bt-${var.binding_name}-${key}-workload")
  }
  workload_groups = merge(
    { for key, group in azurerm_resource_group.workload : key => { id = group.id, name = group.name } },
    { for key, group in data.azurerm_resource_group.workload : key => { id = group.id, name = group.name } },
  )
}

resource "azurerm_resource_group" "workload" {
  for_each = { for key, group in var.workload_resource_groups : key => group if group.create }
  name     = local.workload_names[each.key]
  location = var.location
  tags     = merge(local.tags, { BraintrustIAMOwner = "module", BraintrustDataPlane = each.key })

  lifecycle {
    prevent_destroy = true
  }
}

data "azurerm_resource_group" "workload" {
  for_each = { for key, group in var.workload_resource_groups : key => group if !group.create }
  name     = local.workload_names[each.key]
}

resource "azurerm_user_assigned_identity" "deployment" {
  name                = "bt-${var.binding_name}-deployment"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = var.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "deployment" {
  name                      = "aws-deployment"
  user_assigned_identity_id = azurerm_user_assigned_identity.deployment.id
  issuer                    = var.aws_token_issuer
  subject                   = var.aws_deployment_role_arn
  audience                  = ["api://AzureADTokenExchange"]
}

# Broad infrastructure baseline for the experiment; not the final allowlist.
# Contributor excludes role assignment/definition writes and has no DataActions.
# Management operations can still expose workload data or credentials.
resource "azurerm_role_assignment" "infrastructure" {
  for_each           = local.workload_groups
  name               = uuidv5("url", each.key == "default" ? "${local.role_namespace}/infrastructure-assignment" : "${local.role_namespace}/infrastructure-assignment/${each.key}")
  scope              = each.value.id
  role_definition_id = local.contributor_role_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
}
