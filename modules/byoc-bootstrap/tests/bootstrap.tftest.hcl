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
  target          = azurerm_resource_group.workload["default"]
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

run "baseline_keeps_identity_state_and_workload_scopes_separate" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.infrastructure["default"].scope == azurerm_resource_group.workload["default"].id && azurerm_user_assigned_identity.deployment.resource_group_name == azurerm_resource_group.bootstrap.name && azurerm_resource_group.bootstrap.id != azurerm_resource_group.workload["default"].id
    error_message = "The Deployment identity must live outside its infrastructure-management scope."
  }

  assert {
    condition     = azurerm_role_assignment.state["default"].scope == azurerm_storage_container.state["default"].id && azurerm_role_assignment.state["default"].scope != azurerm_resource_group.bootstrap.id && !azurerm_storage_account.state.shared_access_key_enabled && azurerm_storage_account.state.blob_properties[0].versioning_enabled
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

run "multiple_groups_have_distinct_state_and_scoped_native_grants" {
  command = plan
  variables {
    workload_resource_groups      = { default = {}, second = {}, existing = { name = "customer-approved", create = false } }
    enable_deployment_permissions = true
  }
  override_resource {
    override_during = plan
    target          = azurerm_resource_group.workload["second"]
    values          = { id = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/bt-iam-lab-second-workload" }
  }
  override_data {
    override_during = plan
    target          = data.azurerm_resource_group.workload["existing"]
    values          = { id = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/customer-approved", name = "customer-approved" }
  }
  assert {
    condition     = length(azurerm_resource_group.workload) == 2 && length(data.azurerm_resource_group.workload) == 1 && length(azurerm_role_assignment.infrastructure) == 3 && length(azurerm_role_assignment.runtime_assignments) == 3
    error_message = "Both managed and customer-existing groups must receive only their scoped grants."
  }
  assert {
    condition     = azurerm_storage_container.state["default"].name != azurerm_storage_container.state["second"].name && azurerm_storage_container.evidence["second"].name == "operations-second" && length(azurerm_role_assignment.workload_data) == 12
    error_message = "Each plane requires separate state/evidence containers and workload data grants."
  }
  assert {
    condition     = alltrue([for key, grant in azurerm_role_assignment.runtime_assignments : grant.scope == local.workload_groups[key].id && grant.condition_version == "2.0"]) && alltrue([for role in values(azurerm_role_definition.deployment) : contains(role.assignable_scopes, azurerm_resource_group.bootstrap.id)])
    error_message = "Native IAM grants must be workload-scoped; delegation definitions retain protected assignable scope."
  }
}

run "reject_bootstrap_group_enrollment" {
  command = plan
  variables { workload_resource_groups = { default = { name = "bt-iam-lab-bootstrap", create = false } } }
  expect_failures = [var.workload_resource_groups]
}

run "reject_duplicate_group_enrollment" {
  command = plan
  variables { workload_resource_groups = { default = { name = "approved" }, other = { name = "APPROVED" } } }
  expect_failures = [var.workload_resource_groups]
}

run "assignment_condition_preserves_protected_recipients_and_roles" {
  command = plan
  variables {
    enable_deployment_permissions = true
    protected_principal_ids = [
      "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA",
      "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    ]
  }

  assert {
    condition = alltrue([for principal in [
      "55555555-5555-4555-8555-555555555555",
      "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
      ] : length(regexall(principal, azurerm_role_assignment.runtime_assignments["default"].condition)) == 2
    ])
    error_message = "Both assignment create/update and delete must exclude Deployment and every additional protected principal."
  }

  assert {
    condition = alltrue([for role in [
      "8e3af657-a8ff-443c-a75c-2fe8c4bcb635",
      "18d7d88d-d35e-4fb5-a5c3-7773c20a72d9",
      "f58310d9-a9f6-439a-9e8d-f62e7b41a168",
      azurerm_role_definition.deployment["author"].role_definition_id,
      azurerm_role_definition.deployment["assignments"].role_definition_id,
      azurerm_role_definition.evidence_writer.role_definition_id,
      ] : length(regexall(role, azurerm_role_assignment.runtime_assignments["default"].condition)) == 2
    ])
    error_message = "Both assignment actions must retain the exact privileged and bootstrap role exclusions."
  }

  assert {
    condition = alltrue([for source in ["Request", "Resource"] :
      strcontains(azurerm_role_assignment.runtime_assignments["default"].condition, "@${source}[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}")
    ]) && azurerm_role_assignment.runtime_assignments["default"].condition_version == "2.0"
    error_message = "Condition rendering must preserve the service-principal restriction for request and resource checks."
  }
}

run "human_profiles_are_disabled_by_default" {
  command = plan
  variables { enable_deployment_permissions = true }

  assert {
    condition     = length(azurerm_role_definition.human) == 0 && length(azurerm_role_assignment.human_observer) == 0 && !output.human_access.enabled && length(output.human_access.roles) == 0
    error_message = "Default bootstrap must not create human definitions or grants."
  }
  assert {
    condition     = alltrue([for guid in values(local.human_role_guids) : !strcontains(azurerm_role_assignment.runtime_assignments["default"].condition, guid)])
    error_message = "The disabled human package must preserve the existing Deployment condition."
  }
}

run "human_definitions_are_protected_and_do_not_activate_diagnostics" {
  command = plan
  variables {
    enable_deployment_permissions = true
    enable_human_permissions      = true
  }

  assert {
    condition     = length(azurerm_role_definition.human) == 5 && length(azurerm_role_assignment.human_observer) == 0 && length(output.human_access.roles) == 5 && !output.human_access.diagnostics_activation_implemented
    error_message = "Definitions-only opt-in must expose five roles without assigning human access or claiming Diagnostics activation."
  }
  assert {
    condition = alltrue([for role in values(azurerm_role_definition.human) :
      toset(role.assignable_scopes) == toset([azurerm_resource_group.bootstrap.id, azurerm_resource_group.workload["default"].id]) && role.scope == local.subscription_scope
    ])
    error_message = "Human definitions must retain protected bootstrap assignable scope without becoming subscription-assignable."
  }
  assert {
    condition     = alltrue([for role in values(azurerm_role_definition.human) : length(regexall(role.role_definition_id, azurerm_role_assignment.runtime_assignments["default"].condition)) == 2])
    error_message = "Both direct assignment-create and assignment-delete conditions must exclude every named human role."
  }
  assert {
    condition = alltrue([for key, role in azurerm_role_definition.human :
      jsonencode(toset(role.permissions[0].actions)) == jsonencode(toset(jsondecode(file("${path.module}/permissions/roles/human/${key}.json")).permissions[0].actions)) &&
      jsonencode(toset(role.permissions[0].not_actions)) == jsonencode(toset(jsondecode(file("${path.module}/permissions/roles/human/${key}.json")).permissions[0].notActions)) &&
      jsonencode(toset(role.permissions[0].data_actions)) == jsonencode(toset(jsondecode(file("${path.module}/permissions/roles/human/${key}.json")).permissions[0].dataActions)) &&
      jsonencode(toset(role.permissions[0].not_data_actions)) == jsonencode(toset(jsondecode(file("${path.module}/permissions/roles/human/${key}.json")).permissions[0].notDataActions))
    ])
    error_message = "Every canonical JSON permission/exclusion array must reach its Terraform role definition."
  }
}

run "observer_groups_cover_enrolled_groups_before_clusters_exist" {
  command = plan
  variables {
    enable_human_permissions = true
    workload_resource_groups = { default = {}, existing = { name = "customer-approved", create = false } }
    observer_groups = {
      engineers = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
      reviewers = "BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB"
    }
  }
  override_data {
    override_during = plan
    target          = data.azurerm_resource_group.workload["existing"]
    values          = { id = "/subscriptions/11111111-1111-4111-8111-111111111111/resourceGroups/customer-approved", name = "customer-approved" }
  }

  # Make computed role IDs available to plan assertions, with distinct values
  # so a mistaken Diagnostics binding cannot pass as an Observer assignment.
  override_resource {
    override_during = plan
    target          = azurerm_role_definition.human["observer-management"]
    values = {
      role_definition_resource_id = "/subscriptions/11111111-1111-4111-8111-111111111111/providers/Microsoft.Authorization/roleDefinitions/95bc062f-8517-568b-8350-db2ad7e48db2"
    }
  }
  override_resource {
    override_during = plan
    target          = azurerm_role_definition.human["observer-kubernetes"]
    values = {
      role_definition_resource_id = "/subscriptions/11111111-1111-4111-8111-111111111111/providers/Microsoft.Authorization/roleDefinitions/f67f65ca-d91b-5372-b397-c2d0354f863d"
    }
  }

  assert {
    condition     = length(azurerm_role_assignment.human_observer) == 8 && length(output.human_access.observer_assignments) == 8
    error_message = "Two Observer components must cover every supplied group and enrolled workload group without an AKS resource dependency."
  }
  assert {
    condition = alltrue([for key, grant in azurerm_role_assignment.human_observer :
      grant.scope == local.workload_groups[split("/", key)[1]].id && grant.scope != azurerm_resource_group.bootstrap.id &&
      grant.principal_type == "Group" && grant.principal_id == lower(var.observer_groups[split("/", key)[0]]) &&
      contains([azurerm_role_definition.human["observer-management"].role_definition_resource_id, azurerm_role_definition.human["observer-kubernetes"].role_definition_resource_id], grant.role_definition_id)
    ])
    error_message = "Standing assignments must bind only Observer roles to the designated Entra groups at enrolled workload scopes."
  }
  assert {
    condition = alltrue([for role in values(azurerm_role_definition.human) :
      toset(role.assignable_scopes) == toset(concat([azurerm_resource_group.bootstrap.id], [for group in values(local.workload_groups) : group.id]))
    ]) && length(azurerm_role_definition.deployment) == 0
    error_message = "Human definition enrollment must cover existing and created groups independently of the Deployment opt-in."
  }
}

run "reject_observer_groups_without_human_opt_in" {
  command = plan
  variables { observer_groups = { engineers = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa" } }
  expect_failures = [var.observer_groups]
}

run "reject_invalid_observer_group_id" {
  command = plan
  variables {
    enable_human_permissions = true
    observer_groups          = { engineers = "not-an-entra-object-guid" }
  }
  expect_failures = [var.observer_groups]
}

run "reject_invalid_observer_group_label" {
  command = plan
  variables {
    enable_human_permissions = true
    observer_groups          = { "engineers/unapproved" = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa" }
  }
  expect_failures = [var.observer_groups]
}

run "reject_duplicate_observer_group_ids" {
  command = plan
  variables {
    enable_human_permissions = true
    observer_groups = {
      engineers = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
      duplicate = "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA"
    }
  }
  expect_failures = [var.observer_groups]
}

run "human_profiles_preserve_the_inspection_content_boundary" {
  command = plan
  variables { enable_human_permissions = true }

  assert {
    condition = contains(azurerm_role_definition.human["diagnostics-logs"].permissions[0].actions, "Microsoft.OperationalInsights/workspaces/query/ContainerLogV2/read") && alltrue([
      for action in azurerm_role_definition.human["diagnostics-logs"].permissions[0].actions : !startswith(lower(action), "microsoft.insights/logs/")
    ]) && length(azurerm_role_definition.human["diagnostics-logs"].permissions[0].data_actions) == 0
    error_message = "Collected logs must retain the registered workspace table-query action, not the resource-context action rejected by live role creation."
  }

  assert {
    condition = alltrue(flatten([for key in ["observer-management", "observer-kubernetes"] : [
      for action in concat(tolist(azurerm_role_definition.human[key].permissions[0].actions), tolist(azurerm_role_definition.human[key].permissions[0].data_actions)) :
      !strcontains(action, "*") && (endswith(lower(action), "/read") || action == "Microsoft.ContainerService/managedClusters/listClusterUserCredential/action")
    ]])) && length(azurerm_role_definition.human["observer-management"].permissions[0].data_actions) == 0
    error_message = "Observer must retain enumerated reads with only the user connection-configuration exception."
  }
  assert {
    condition = alltrue([for action in azurerm_role_definition.human["observer-kubernetes"].permissions[0].data_actions :
      can(regex("^Microsoft.ContainerService/managedClusters/(namespaces|nodes|metrics\\.k8s\\.io/(nodes|pods))/read$", action))
    ])
    error_message = "Observer Kubernetes reads must stay limited to topology and metrics, excluding pod/controller specs and logs."
  }
  assert {
    condition = alltrue(flatten([for role in values(azurerm_role_definition.human) : [
      for action in concat(tolist(role.permissions[0].actions), tolist(role.permissions[0].data_actions)) :
      !strcontains(action, "*") && !startswith(lower(action), "microsoft.authorization/") &&
      !strcontains(lower(action), "/rbac.authorization.k8s.io/") && !strcontains(lower(action), "/secrets/") &&
      !endswith(lower(action), "/listkeys/action") && !endswith(lower(action), "/listclusteradmincredential/action")
    ]]))
    error_message = "Human profiles must not acquire wildcard, IAM/RBAC, direct Secret/key-listing or admin-credential grants."
  }
}
