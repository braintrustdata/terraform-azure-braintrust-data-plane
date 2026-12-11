locals {
  evidence_role_spec = jsondecode(file("${path.module}/permissions/roles/operation-record-writer.json"))
}

resource "azurerm_storage_account" "state" {
  name                            = var.state_storage_account_name
  resource_group_name             = azurerm_resource_group.bootstrap.name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false
  tags                            = local.tags

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "state" {
  for_each              = var.workload_resource_groups
  name                  = each.key == "default" ? "tfstate" : "tfstate-${each.key}"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_role_assignment" "state" {
  for_each           = var.workload_resource_groups
  name               = uuidv5("url", each.key == "default" ? "${local.role_namespace}/state-assignment" : "${local.role_namespace}/state-assignment/${each.key}")
  scope              = azurerm_storage_container.state[each.key].id
  role_definition_id = local.blob_contributor_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_storage_container" "evidence" {
  for_each              = var.workload_resource_groups
  name                  = "operations-${each.key}"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
  lifecycle {
    prevent_destroy = true
  }
}

# This permits writing evidence, including overwriting a blob; it is not WORM.
resource "azurerm_role_definition" "evidence_writer" {
  role_definition_id = uuidv5("url", "${local.role_namespace}/evidence-writer")
  name               = "bt-${var.binding_name}-evidence-writer"
  scope              = local.subscription_scope
  description        = "Write operation records in designated evidence containers; no blob read/delete grant."
  dynamic "permissions" {
    for_each = local.evidence_role_spec.permissions
    content {
      actions          = permissions.value.actions
      not_actions      = permissions.value.notActions
      data_actions     = permissions.value.dataActions
      not_data_actions = permissions.value.notDataActions
    }
  }
  assignable_scopes = [azurerm_resource_group.bootstrap.id]
}

resource "azurerm_role_assignment" "evidence" {
  for_each           = var.workload_resource_groups
  name               = uuidv5("url", "${local.role_namespace}/evidence-assignment/${each.key}")
  scope              = azurerm_storage_container.evidence[each.key].id
  role_definition_id = azurerm_role_definition.evidence_writer.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.deployment.principal_id
  principal_type     = "ServicePrincipal"
}
