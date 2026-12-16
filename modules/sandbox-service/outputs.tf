output "endpoint" {
  description = "Private mTLS Sandbox Service discovery URL (loopRuntime.sandbox.dnsUrl)."
  value       = "https://${local.hostname}:9400"
  # Loop must not use the service before the chart is installed.
  depends_on = [kubernetes_job_v1.install]
}

output "client_tls_key_vault_secrets" {
  description = "Key Vault secret names Loop Runtime mounts as client.pem, client.key and server-ca.pem. Populated by the installer."
  value = {
    client_cert = local.tls_secret_names["client_cert"]
    client_key  = local.tls_secret_names["client_key"]
    server_ca   = local.tls_secret_names["server_ca"]
  }
  # Loop Runtime cannot mount them before the installer writes them and its grants exist.
  depends_on = [kubernetes_job_v1.install, azurerm_role_assignment.loop_runtime_client_tls]
}

output "cluster_name" {
  description = "Sandbox Service AKS cluster name."
  value       = azurerm_kubernetes_cluster.sandbox.name
}

output "cluster_id" {
  description = "Sandbox Service AKS cluster ID."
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
  description = "Worker ASG for caller-owned NSG rules. AKS attaches it to worker nodes only with the NodePublicIPNSGControlPreview feature registered."
  value       = azurerm_application_security_group.workers.id
}

output "system_application_security_group_id" {
  description = "System node ASG for caller-owned NSG rules. AKS attaches it to the system node only with the NodePublicIPNSGControlPreview feature registered."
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

output "kubernetes" {
  description = "Sandbox cluster API endpoint and CA for the kubernetes provider that creates the installer Job. Authenticate with an Entra ID token for the AKS server application (kubelogin)."
  value = {
    host                   = nonsensitive(azurerm_kubernetes_cluster.sandbox.kube_config[0].host)
    cluster_ca_certificate = nonsensitive(azurerm_kubernetes_cluster.sandbox.kube_config[0].cluster_ca_certificate)
  }
}

output "installer_revision" {
  description = "Installer configuration revision, after the installer Job succeeds."
  value       = local.installer_revision
  depends_on  = [kubernetes_job_v1.install]
}

output "installer_execution_token" {
  description = "Installer Job name suffix, stable until the installer configuration changes or the run is replaced."
  value       = local.execution_token
}

output "pki_vault_name" {
  description = "Dedicated sandbox TLS vault for the Loop Runtime CSI mount."
  value       = azurerm_key_vault.pki.name
}

output "blob_data_role_id" {
  description = "Role definition for container-scoped Loop blob access."
  value       = azurerm_role_definition.blob_data.role_definition_resource_id
}
