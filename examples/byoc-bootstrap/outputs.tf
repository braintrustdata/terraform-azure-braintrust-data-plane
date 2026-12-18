output "deployment_identity" {
  description = "Configured Deployment identity and federation claims."
  value       = module.byoc_bootstrap.deployment_identity
}

output "state_backend" {
  description = "Separate workload backend settings; do not use for bootstrap's own state."
  value       = module.byoc_bootstrap.state_backend
}

output "workloads" {
  description = "Approved groups and independent state and operation-record destinations."
  value       = module.byoc_bootstrap.workloads
}

output "human_access" {
  description = "Human role IDs and standing Observer grants for configured groups. Diagnostics activation is separate."
  value       = module.byoc_bootstrap.human_access
}
