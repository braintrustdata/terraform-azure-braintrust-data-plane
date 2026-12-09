output "endpoint" {
  description = "Private mTLS Sandbox Service discovery URL (loopRuntime.sandbox.dnsUrl)."
  value       = "https://${local.hostname}:9400"
  # Loop must not use the service before the chart is installed.
  depends_on = [azapi_resource.install]
}

output "client_tls_key_vault_secrets" {
  description = "Key Vault secret names Loop Runtime mounts as client.pem, client.key and server-ca.pem. Populated by the installer."
  value = {
    client_cert = azurerm_key_vault_secret.tls["client_cert"].name
    client_key  = azurerm_key_vault_secret.tls["client_key"].name
    server_ca   = azurerm_key_vault_secret.tls["server_ca"].name
  }
  depends_on = [azapi_resource.install]
}

output "tls_revision" {
  description = "Revision of the installed TLS certificates, reported by the installer."
  value       = try(azapi_resource.install.output.properties.outputs.tls_revision, null)
}

output "cluster_name" {
  description = "Private Sandbox Service AKS cluster name."
  value       = azurerm_kubernetes_cluster.sandbox.name
}

output "cluster_id" {
  description = "Private Sandbox Service AKS cluster ID."
  value       = azurerm_kubernetes_cluster.sandbox.id
}

output "worker_node_pool_name" {
  description = "Current Terraform-managed worker pool."
  value       = azurerm_kubernetes_cluster_node_pool.workers.name
}

output "sandbox_image" {
  description = "Sandbox Service guest image pinned with the chart and service release (loopRuntime.sandbox.image)."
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

output "nodes_subnet_cidr" {
  description = "Sandbox node CIDR; the source of worker connections to Loop's forward proxy (loopRuntime.sandbox.egressGateway.sourceRanges)."
  value       = var.nodes_subnet_cidr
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
  description = "Static IP of Loop's internal forward-proxy load balancer (loopRuntime.sandbox.egressGateway.address)."
  value       = var.loop_egress_gateway_ip
}

output "loop_egress_gateway_url" {
  description = "Forward-proxy URL workers use (loopRuntime.sandbox.egressGateway.url)."
  value       = "http://${var.loop_egress_gateway_ip}:4002"
}
