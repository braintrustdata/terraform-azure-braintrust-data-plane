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
    condition     = length(azurerm_role_definition.runtime_iam) == 0 && length(azurerm_role_assignment.assignment_controller) == 0 && length(azurerm_role_assignment.runtime_role_author) == 0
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

run "dynamic_mode_separates_role_author_from_assignment_controller" {
  command = plan

  variables {
    enable_dynamic_runtime_iam         = true
    aws_assignment_controller_role_arn = "arn:aws:iam::123456789012:role/byoc/assignment-controller"
    protected_principal_ids            = ["AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA"]
  }

  assert {
    condition = (
      length(azurerm_role_assignment.runtime_role_author) == 1 &&
      length(azurerm_role_assignment.assignment_controller) == 1 &&
      azurerm_user_assigned_identity.assignment_controller[0].resource_group_name == azurerm_resource_group.bootstrap.name &&
      azurerm_federated_identity_credential.assignment_controller[0].subject == var.aws_assignment_controller_role_arn
    )
    error_message = "Dynamic mode must keep assignment credentials in the protected bootstrap group and never give Deployment direct assignment authority."
  }

  assert {
    condition = (
      azurerm_resource_group_policy_assignment.runtime_role_content[0].resource_group_id == azurerm_resource_group.workload.id &&
      azurerm_resource_group_policy_assignment.runtime_role_content[0].enforce &&
      strcontains(azurerm_policy_definition.runtime_role_content[0].policy_rule, "Microsoft.Authorization/*") &&
      strcontains(azurerm_role_assignment.assignment_controller[0].condition, "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa")
    )
    error_message = "The workload policy and protected-principal ABAC condition must be present."
  }
}

run "reject_dynamic_mode_without_separate_source_role" {
  command = plan

  variables {
    enable_dynamic_runtime_iam = true
  }

  expect_failures = [var.aws_assignment_controller_role_arn]
}
