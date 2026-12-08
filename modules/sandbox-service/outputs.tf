output "endpoint" {
  description = "Private mTLS Sandbox Service discovery URL."
  value       = "https://${local.hostname}:9400"
}

output "client_tls_secret_id" {
  description = "Versionless Key Vault secret ID of the client TLS bundle. Populated by the installer."
  value       = azurerm_key_vault_secret.tls["client"].resource_versionless_id
  # Loop must not read the bundle before the chart that trusts it is installed.
  depends_on = [azapi_resource_action.install]
}

output "client_tls_secret_name" {
  description = "Key Vault secret name of the client TLS bundle, for the main cluster's SecretProviderClass."
  value       = azurerm_key_vault_secret.tls["client"].name
}

output "cluster_name" {
  description = "Private Sandbox Service AKS cluster name."
  value       = azurerm_kubernetes_cluster.sandbox.name
}

output "cluster_id" {
  description = "Private Sandbox Service AKS cluster ID."
  value       = azurerm_kubernetes_cluster.sandbox.id
}

output "kubernetes_api_url" {
  description = "Private Kubernetes API URL for Loop Runtime worker discovery."
  value       = "https://${azurerm_kubernetes_cluster.sandbox.private_fqdn}"
}

output "worker_node_pool_name" {
  description = "Current Terraform-managed worker pool."
  value       = azurerm_kubernetes_cluster_node_pool.workers.name
}

output "sandbox_image" {
  description = "Sandbox Service guest image pinned with the chart and service release."
  value       = local.versions["sandbox-image"]
}

output "checkpoint_store" {
  description = "Durable filesystem checkpoint location. Retain it until its checkpoints are no longer needed."
  value       = local.checkpoint_store
}

output "nodes_subnet_id" {
  description = "Dedicated Sandbox Service node subnet ID."
  value       = azurerm_subnet.nodes.id
}

output "worker_application_security_group_id" {
  description = "Worker ASG for caller-owned NSG rules."
  value       = azurerm_application_security_group.workers.id
}

output "system_application_security_group_id" {
  description = "System node ASG for caller-owned NSG rules."
  value       = azurerm_application_security_group.system.id
}

output "loop_egress_gateway_ip" {
  description = "Static IP the main Helm release must assign to Loop's internal forward-proxy load balancer."
  value       = var.loop_egress_gateway_ip
}

output "loop_egress_gateway_url" {
  description = "Forward-proxy URL workers use (LOOP_RUNTIME_SANDBOX_EGRESS_GATEWAY_URL)."
  value       = local.loop_egress_gateway_url
}
