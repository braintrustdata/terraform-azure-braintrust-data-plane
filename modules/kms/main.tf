locals {
  tags = merge(
    {
      BraintrustDeploymentName = var.deployment_name
    },
    var.custom_tags
  )

  # With public access disabled, always send the trusted-service exception that
  # PostgreSQL and storage encryption keys need. Otherwise omit the block, so
  # upgrades keep any firewall rules managed outside this module.
  network_acls = (
    var.key_vault_network_access.network_acls == null && !var.key_vault_network_access.public_network_access_enabled
    ? { default_action = "Deny", bypass = "AzureServices", ip_rules = toset([]) }
    : var.key_vault_network_access.network_acls
  )
}

resource "azurerm_key_vault" "main" {
  name                = "${var.deployment_name}-kv"
  location            = var.location
  resource_group_name = var.resource_group_name
  tenant_id           = data.azurerm_client_config.current.tenant_id

  sku_name = "standard"

  enabled_for_disk_encryption   = true
  soft_delete_retention_days    = 7
  purge_protection_enabled      = true
  public_network_access_enabled = var.key_vault_network_access.public_network_access_enabled
  rbac_authorization_enabled    = true

  dynamic "network_acls" {
    for_each = local.network_acls == null ? [] : [local.network_acls]
    content {
      default_action = network_acls.value.default_action
      bypass         = network_acls.value.bypass
      ip_rules       = network_acls.value.ip_rules
    }
  }

  tags = local.tags
}

data "azurerm_client_config" "current" {}

# The vault uses Azure RBAC, and Azure subscription roles such as Owner give no
# access to its secrets and keys. Terraform creates both, so the identity that
# runs it needs a data role on the vault. Pin this grant rather than moving it
# between CI and developers when the signed-in Terraform caller changes.
resource "azurerm_role_assignment" "terraform_key_vault_administrator" {
  count                = var.grant_terraform_key_vault_administrator ? 1 : 0
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Administrator"
  principal_id         = var.terraform_key_vault_administrator_principal_id
}

# Key Vault data roles take a few minutes to apply, and the azurerm provider
# does not retry a 403.
resource "time_sleep" "terraform_key_vault_administrator" {
  count           = var.grant_terraform_key_vault_administrator ? 1 : 0
  create_duration = "120s"
  triggers = {
    role_assignment = azurerm_role_assignment.terraform_key_vault_administrator[0].id
  }
}
