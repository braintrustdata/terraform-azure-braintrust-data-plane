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
  runtime_role_specs = {
    role_author        = jsondecode(file("${path.module}/roles/runtime-role-author.json"))
    assignment_manager = jsondecode(file("${path.module}/roles/runtime-assignment-manager.json"))
  }
}

# Bootstrap and workload administration are deliberately separate scopes.
resource "azurerm_resource_group" "bootstrap" {
  name     = "bt-${var.binding_name}-bootstrap"
  location = var.location
  tags     = local.tags
}

resource "azurerm_resource_group" "workload" {
  name     = "bt-${var.binding_name}-workload"
  location = var.location
  tags     = merge(local.tags, { BraintrustIAMOwner = "module" })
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
  name               = uuidv5("url", "${local.role_namespace}/infrastructure-assignment")
  scope              = azurerm_resource_group.workload.id
  role_definition_id = local.contributor_role_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
}

# Candidate protection: definitions include the protected bootstrap scope,
# while role-authoring grants are workload-scoped. Live proof must include
# attempted updates that remove the protected assignable scope.
resource "azurerm_role_definition" "runtime_iam" {
  for_each = var.enable_experimental_runtime_iam ? local.runtime_role_specs : {}

  role_definition_id = uuidv5("url", "${local.role_namespace}/${each.key}")
  name               = "bt-${var.binding_name}-${each.value.name}"
  scope              = local.subscription_scope
  description        = each.value.description

  permissions {
    actions          = each.value.actions
    not_actions      = each.value.not_actions
    data_actions     = each.value.data_actions
    not_data_actions = each.value.not_data_actions
  }

  assignable_scopes = [
    azurerm_resource_group.bootstrap.id,
    azurerm_resource_group.workload.id,
  ]
}

resource "azurerm_role_assignment" "runtime_role_author" {
  count = var.enable_experimental_runtime_iam ? 1 : 0

  name               = uuidv5("url", "${local.role_namespace}/role-author-assignment")
  scope              = azurerm_resource_group.workload.id
  role_definition_id = azurerm_role_definition.runtime_iam["role_author"].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_assignment" "runtime_assignment_manager" {
  count = var.enable_experimental_runtime_iam ? 1 : 0

  name               = uuidv5("url", "${local.role_namespace}/assignment-manager-assignment")
  scope              = azurerm_resource_group.workload.id
  role_definition_id = azurerm_role_definition.runtime_iam["assignment_manager"].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
  condition_version  = "2.0"
  condition          = local.runtime_assignment_condition

  lifecycle {
    precondition {
      condition = length(setintersection(
        toset([for id in var.runtime_role_definition_ids : lower(id)]),
        toset([for key in keys(local.runtime_role_specs) : uuidv5("url", "${local.role_namespace}/${key}")]),
      )) == 0
      error_message = "Bootstrap-owned delegation roles cannot appear in the runtime assignment allowlist."
    }
  }
}
