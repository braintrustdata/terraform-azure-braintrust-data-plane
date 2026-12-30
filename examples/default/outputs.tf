output "resource_group_name" {
  description = "Name of the resource group"
  value       = module.braintrust.resource_group_name
}

output "postgres_database_fqdn" {
  description = "FQDN of the PostgreSQL database"
  value       = module.braintrust.postgres_database_fqdn
}

output "postgres_database_name" {
  description = "Name of the PostgreSQL database"
  value       = module.braintrust.postgres_database_name
}

output "postgres_password_secret_name" {
  description = "Name of the Key Vault secret containing the PostgreSQL password"
  value       = module.braintrust.postgres_password_secret_name
}

output "redis_hostname" {
  description = "Hostname of the Redis cache"
  value       = module.braintrust.redis_hostname
}

output "redis_password_secret_name" {
  description = "Name of the Key Vault secret containing the Redis password"
  value       = module.braintrust.redis_password_secret_name
}

output "storage_account_name" {
  description = "Name of the storage account"
  value       = module.braintrust.storage_account_name
}

output "key_vault_name" {
  description = "Name of the Key Vault"
  value       = module.braintrust.application_key_vault.name
}

output "key_vault_uri" {
  description = "URI for a module-created vault. Empty for a supplied vault."
  value       = module.braintrust.key_vault_uri
}

output "application_key_vault" {
  description = "Vault and secret names for application CSI, including the selected license secret."
  value       = module.braintrust.application_key_vault
}

output "brainstore_license" {
  description = "License ownership and rotation references without the license value."
  value       = module.braintrust.brainstore_license
}

output "helm_object_storage_values" {
  description = "Storage account and container names for Helm."
  value       = module.braintrust.helm_object_storage_values
}

output "aks_cluster_id" {
  description = "AKS resource ID for Azure role assignments"
  value       = module.braintrust.aks_cluster_id
}

output "connect_to_cluster" {
  description = "Command to connect to the AKS cluster"
  value       = "az aks get-credentials --resource-group ${module.braintrust.resource_group_name} --name ${module.braintrust.aks_cluster_name}"
}

output "front_door_endpoint_url" {
  description = "URL of the Azure Front Door endpoint (if enabled)"
  value       = module.braintrust.front_door_endpoint_url
}

output "front_door_endpoint_hostname" {
  description = "Hostname of the Azure Front Door endpoint (if enabled)"
  value       = module.braintrust.front_door_endpoint_hostname
}

output "workload_identity_client_id" {
  description = "Client ID of the Braintrust workload identity (use this for Kubernetes service account annotations)"
  value       = module.braintrust.workload_identity_client_id
}

output "azure_tenant_id" {
  description = "Azure tenant ID (use this for Kubernetes workload identity configuration)"
  value       = module.braintrust.azure_tenant_id
}

output "loop_runtime_helm_values" {
  description = "Loop Runtime chart overlay for this deployment."
  value       = module.braintrust.loop_runtime_helm_values
}
