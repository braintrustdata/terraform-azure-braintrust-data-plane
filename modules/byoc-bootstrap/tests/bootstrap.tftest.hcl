mock_provider "azurerm" {
  override_during = plan
  mock_data "azurerm_client_config" {
    defaults = {
      subscription_id = "11111111-1111-4111-8111-111111111111"
      tenant_id       = "22222222-2222-4222-8222-222222222222"
      object_id       = "33333333-3333-4333-8333-333333333333"
      client_id       = "44444444-4444-4444-8444-444444444444"
    }
  }

  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/bt-iam-lab-bootstrap/providers/Microsoft.ManagedIdentity/userAssignedIdentities/bt-iam-lab-deployment"
      principal_id = "55555555-5555-4555-8555-555555555555"
      client_id    = "66666666-6666-4666-8666-666666666666"
    }
  }

  mock_resource "azurerm_storage_account" {
    defaults = {
      id = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/bt-iam-lab-bootstrap/providers/Microsoft.Storage/storageAccounts/btiamlabstate"
    }
  }

  mock_resource "azurerm_storage_container" {
    defaults = {
      id = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/bt-iam-lab-bootstrap/providers/Microsoft.Storage/storageAccounts/btiamlabstate/blobServices/default/containers/tfstate"
    }
  }
}

override_resource {
  override_during = plan
  target          = azurerm_resource_group.bootstrap
  values = {
    id = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/bt-iam-lab-bootstrap"
  }
}

override_resource {
  override_during = plan
  target          = azurerm_resource_group.workload
  values = {
    id = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/bt-iam-lab-workload"
  }
}

variables {
  binding_name               = "iam-lab"
  location                   = "eastus2"
  aws_token_issuer           = "https://example-issuer.tokens.sts.global.api.aws"
  aws_deployment_role_arn    = "arn:aws:iam::123456789012:role/byoc/customer-iam-lab"
  state_storage_account_name = "btiamlabstate"
}

run "baseline_is_scoped_without_runtime_iam" {
  command = plan

  assert {
    condition     = length(azurerm_role_definition.runtime_iam) == 0 && length(azurerm_role_assignment.runtime_assignment_manager) == 0 && length(azurerm_role_assignment.runtime_role_author) == 0
    error_message = "Runtime IAM authoring/delegation must remain off by default."
  }

  assert {
    condition     = azurerm_role_assignment.infrastructure.scope == azurerm_resource_group.workload.id && azurerm_user_assigned_identity.deployment.resource_group_name == azurerm_resource_group.bootstrap.name && azurerm_resource_group.bootstrap.id != azurerm_resource_group.workload.id
    error_message = "The Deployment identity must live outside its infrastructure-management scope."
  }

  assert {
    condition     = azurerm_role_assignment.state.scope == azurerm_storage_container.state.id && azurerm_role_assignment.state.scope != azurerm_resource_group.bootstrap.id && !azurerm_storage_account.state.shared_access_key_enabled && azurerm_storage_account.state.blob_properties[0].versioning_enabled
    error_message = "State must use container-scoped Entra access and versioning, with shared keys disabled."
  }

  assert {
    condition     = azurerm_federated_identity_credential.deployment.subject == var.aws_deployment_role_arn && azurerm_federated_identity_credential.deployment.issuer == var.aws_token_issuer && azurerm_federated_identity_credential.deployment.audience == tolist(["api://AzureADTokenExchange"])
    error_message = "Federation must bind the exact source role, issuer, and Entra audience."
  }
}

run "experimental_delegation_keeps_protected_scope_and_conditions" {
  command = plan

  variables {
    enable_experimental_runtime_iam = true
    runtime_role_definition_ids     = ["77777777-7777-4777-8777-777777777777"]
    protected_principal_ids         = ["AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA"]
  }

  assert {
    condition = alltrue([
      for role in azurerm_role_definition.runtime_iam :
      contains(role.assignable_scopes, azurerm_resource_group.bootstrap.id) && contains(role.assignable_scopes, azurerm_resource_group.workload.id)
    ]) && azurerm_role_assignment.runtime_role_author[0].scope == azurerm_resource_group.workload.id && azurerm_role_assignment.runtime_assignment_manager[0].scope == azurerm_resource_group.workload.id
    error_message = "Protected definitions require bootstrap authority, while delegation grants are limited to workload scope."
  }

  assert {
    condition = alltrue([
      for part in [
        "ActionMatches{'Microsoft.Authorization/roleAssignments/write'}",
        "ActionMatches{'Microsoft.Authorization/roleAssignments/delete'}",
        "@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId]",
        "@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId]",
        "@Request[Microsoft.Authorization/roleAssignments:PrincipalId]",
        "@Resource[Microsoft.Authorization/roleAssignments:PrincipalId]",
        "@Request[Microsoft.Authorization/roleAssignments:PrincipalType]",
        "@Resource[Microsoft.Authorization/roleAssignments:PrincipalType]",
        "55555555-5555-4555-8555-555555555555",
        "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
        "77777777-7777-4777-8777-777777777777",
      ] : strcontains(azurerm_role_assignment.runtime_assignment_manager[0].condition, part)
    ]) && azurerm_role_assignment.runtime_assignment_manager[0].condition_version == "2.0"
    error_message = "Both write and delete must retain role/principal restrictions and automatically protect Deployment itself."
  }
}

run "reject_empty_delegation_allowlist" {
  command = plan
  variables {
    enable_experimental_runtime_iam = true
  }
  expect_failures = [var.runtime_role_definition_ids]
}

run "reject_role_name_in_place_of_guid" {
  command = plan
  variables {
    runtime_role_definition_ids = ["Owner"]
  }
  expect_failures = [var.runtime_role_definition_ids]
}

run "reject_wildcard_source_role" {
  command = plan
  variables {
    aws_deployment_role_arn = "arn:aws:iam::123456789012:role/byoc/*"
  }
  expect_failures = [var.aws_deployment_role_arn]
}

run "reject_sts_api_endpoint_as_issuer" {
  command = plan
  variables {
    aws_token_issuer = "https://sts.amazonaws.com"
  }
  expect_failures = [var.aws_token_issuer]
}

run "reject_bootstrap_role_in_runtime_allowlist" {
  command = plan
  variables {
    enable_experimental_runtime_iam = true
    runtime_role_definition_ids     = [uuidv5("url", "/subscriptions/11111111-1111-4111-8111-111111111111/braintrust-byoc/iam-lab/role_author")]
  }
  expect_failures = [azurerm_role_assignment.runtime_assignment_manager[0]]
}
