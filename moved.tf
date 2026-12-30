# Preserve the existing license secret when adding the customer-owned path.
moved {
  from = azurerm_key_vault_secret.brainstore_license_key
  to   = azurerm_key_vault_secret.brainstore_license_key[0]
}

# Resource group is now conditional
moved {
  from = azurerm_resource_group.main
  to   = azurerm_resource_group.main[0]
}
