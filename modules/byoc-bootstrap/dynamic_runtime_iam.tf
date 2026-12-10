# Sandbox-only split authority. The controller must run outside any resource
# that Deployment can alter; this bootstrap does not host that service.
resource "azurerm_user_assigned_identity" "assignment_controller" {
  count = var.enable_dynamic_runtime_iam ? 1 : 0

  name                = "bt-${var.binding_name}-assignment-controller"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = var.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "assignment_controller" {
  count = var.enable_dynamic_runtime_iam ? 1 : 0

  name                      = "aws-assignment-controller"
  user_assigned_identity_id = azurerm_user_assigned_identity.assignment_controller[0].id
  issuer                    = var.aws_token_issuer
  subject                   = var.aws_assignment_controller_role_arn
  audience                  = ["api://AzureADTokenExchange"]
}

resource "azurerm_policy_definition" "runtime_role_content" {
  count = var.enable_dynamic_runtime_iam ? 1 : 0

  name         = "bt-${var.binding_name}-runtime-role-content"
  policy_type  = "Custom"
  mode         = "All"
  display_name = "Braintrust runtime role IAM content guardrail"
  description  = "Sandbox-only: deny Authorization actions and wildcard permissions in workload-scoped runtime roles."
  policy_rule = jsonencode({
    if = {
      allOf = [
        { field = "type", equals = "Microsoft.Authorization/roleDefinitions" },
        {
          anyOf = [
            {
              count = {
                field = "Microsoft.Authorization/roleDefinitions/permissions[*].actions[*]"
                where = {
                  anyOf = [
                    { value = "[current()]", like = "Microsoft.Authorization/*" },
                    { value = "[current()]", contains = "*" },
                  ]
                }
              }
              greater = 0
            },
            {
              count = {
                field = "Microsoft.Authorization/roleDefinitions/permissions[*].dataActions[*]"
                where = {
                  anyOf = [
                    { value = "[current()]", like = "Microsoft.Authorization/*" },
                    { value = "[current()]", contains = "*" },
                  ]
                }
              }
              greater = 0
            },
          ]
        },
      ]
    }
    then = { effect = "deny" }
  })
}

resource "azurerm_resource_group_policy_assignment" "runtime_role_content" {
  count = var.enable_dynamic_runtime_iam ? 1 : 0

  name                 = "bt-${var.binding_name}-runtime-role-content"
  resource_group_id    = azurerm_resource_group.workload.id
  policy_definition_id = azurerm_policy_definition.runtime_role_content[0].id
  display_name         = "Braintrust runtime role IAM content guardrail"
  enforce              = true
}

resource "azurerm_role_assignment" "assignment_controller" {
  count = var.enable_dynamic_runtime_iam ? 1 : 0

  name               = uuidv5("url", "${local.role_namespace}/assignment-controller-grant")
  scope              = azurerm_resource_group.workload.id
  role_definition_id = azurerm_role_definition.runtime_iam["controller"].role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.assignment_controller[0].principal_id
  principal_type     = "ServicePrincipal"
  condition_version  = "2.0"
  condition          = local.controller_assignment_condition

  depends_on = [azurerm_resource_group_policy_assignment.runtime_role_content]
}
