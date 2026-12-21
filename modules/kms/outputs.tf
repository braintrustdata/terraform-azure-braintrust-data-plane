output "key_vault_id" {
  description = "Application vault ID after any optional pinned Terraform principal grant"
  value       = azurerm_key_vault.main.id
  # Secrets and keys in the vault wait for the pinned Terraform principal's grant.
  depends_on = [time_sleep.terraform_key_vault_administrator]
}

output "key_vault_name" {
  description = "The name of the Key Vault"
  value       = azurerm_key_vault.main.name
}

output "key_vault_uri" {
  description = "The URI of the Key Vault"
  value       = azurerm_key_vault.main.vault_uri
}

output "key_vault_application_security_group_name" {
  value       = azurerm_application_security_group.main_kv_endpoint.name
  description = "Name of the key vault application security group"
}

output "private_dns_zone_id" {
  description = "Key Vault zone shared by private endpoints in this VNet."
  value       = azurerm_private_dns_zone.key_vault.id
  depends_on  = [azurerm_private_dns_zone_virtual_network_link.key_vault]
}
