output "resource_group_name" {
  value       = local.resource_group_name
  description = "Name of the resource group containing Braintrust resources"
}

output "main_vnet_id" {
  value       = var.existing_vnet.id == "" ? module.main_vnet[0].vnet_id : var.existing_vnet.id
  description = "ID of the main VNet that contains the Braintrust resources"
}

output "main_vnet_name" {
  value       = var.existing_vnet.id == "" ? module.main_vnet[0].vnet_name : var.existing_vnet.name
  description = "Name of the main VNet that contains the Braintrust resources"
}

output "main_vnet_address_space" {
  value       = var.existing_vnet.id == "" ? module.main_vnet[0].vnet_address_space : var.existing_vnet.address_space
  description = "Address space of the main VNet"
}

output "services_subnet_id" {
  value       = var.existing_vnet.id == "" ? module.main_vnet[0].services_subnet_id : var.existing_vnet.services_subnet_id
  description = "ID of the services subnet"
}

output "services_network_security_group_id" {
  value       = var.existing_vnet.id == "" ? module.main_vnet[0].services_network_security_group_id : ""
  description = "ID of the services network security group"
}

output "private_endpoint_subnet_id" {
  value       = var.existing_vnet.id == "" ? module.main_vnet[0].private_endpoint_subnet_id : var.existing_vnet.private_endpoint_subnet_id
  description = "ID of the private endpoint subnet"
}

output "private_endpoint_network_security_group_id" {
  value       = var.existing_vnet.id == "" ? module.main_vnet[0].private_endpoint_network_security_group_id : var.existing_vnet.private_endpoint_network_security_group_id
  description = "ID of the private endpoint subnet's network security group"
}

output "postgres_database_id" {
  value       = module.database.postgres_database_id
  description = "ID of the main Braintrust Postgres database"
}

output "postgres_database_fqdn" {
  value       = module.database.postgres_database_fqdn
  description = "FQDN of the PostgreSQL database"
}

output "postgres_database_name" {
  value       = module.database.postgres_database_name
  description = "Name of the PostgreSQL database"
}

output "postgres_database_username" {
  value       = module.database.postgres_database_username
  description = "Username for the PostgreSQL database"
}

output "postgres_password_secret_id" {
  value       = module.database.postgres_password_secret_id
  description = "ID of the Key Vault secret for the PostgreSQL database"
}

output "postgres_password_secret_name" {
  value       = module.database.postgres_password_secret_name
  description = "Name of the Key Vault secret for the PostgreSQL database"
}

output "postgres_application_security_group_name" {
  value       = module.database.postgres_application_security_group_name
  description = "Name of the postgres application security group"
}

output "redis_id" {
  value       = module.redis.redis_id
  description = "ID of the Redis instance"
}

output "redis_hostname" {
  value       = module.redis.redis_hostname
  description = "The hostname of the Redis Cache"
}

output "redis_ssl_port" {
  value       = module.redis.redis_ssl_port
  description = "The SSL port of the Redis Cache"
}

output "redis_password_secret_id" {
  value       = module.redis.redis_password_secret_id
  description = "The ID of the Key Vault secret for the Redis Cache password"
}

output "redis_password_secret_name" {
  value       = module.redis.redis_password_secret_name
  description = "The name of the Key Vault secret for the Redis Cache password"
}

output "redis_application_security_group_name" {
  value       = module.redis.redis_application_security_group_name
  description = "Name of the redis application security group"
}

output "storage_account_id" {
  value       = module.storage.storage_account_id
  description = "The ID of the storage account"
}

output "storage_account_name" {
  value       = module.storage.storage_account_name
  description = "The name of the storage account"
}

output "primary_blob_endpoint" {
  value       = module.storage.primary_blob_endpoint
  description = "The primary blob endpoint URL"
}

output "brainstore_container_name" {
  value       = module.storage.brainstore_container_name
  description = "The name of the brainstore container"
}

output "responses_container_name" {
  value       = module.storage.responses_container_name
  description = "The name of the responses container"
}

output "code_bundles_container_name" {
  value       = module.storage.code_bundles_container_name
  description = "The name of the code-bundles container"
}

output "helm_object_storage_values" {
  description = "Convenience output: objectStorage values for the Helm chart's values.yaml"
  value = {
    storageAccountName  = module.storage.storage_account_name
    brainstoreContainer = module.storage.brainstore_container_name
    responseContainer   = module.storage.responses_container_name
    codeBundleContainer = module.storage.code_bundles_container_name
  }
}

output "storage_identity_id" {
  value       = module.storage.storage_identity_id
  description = "The ID of the user-assigned managed identity used by the storage account"
}

output "storage_identity_principal_id" {
  value       = module.storage.storage_identity_principal_id
  description = "The principal ID of the user-assigned managed identity used by the storage account"
}

output "key_vault_id" {
  value       = var.key_vault_id == null ? module.kms[0].key_vault_id : var.key_vault_id
  description = "The ID of the Key Vault"
}

output "key_vault_name" {
  value       = var.key_vault_id == null ? module.kms[0].key_vault_name : ""
  description = "The name of the Key Vault"
}

output "key_vault_uri" {
  value       = var.key_vault_id == null ? module.kms[0].key_vault_uri : ""
  description = "The URI of the Key Vault"
}

output "key_vault_application_security_group_name" {
  value       = var.key_vault_id == null ? module.kms[0].key_vault_application_security_group_name : ""
  description = "Name of the key vault application security group"
}


output "kube_config" {
  value       = var.create_aks_cluster ? module.k8s[0].kube_config : null
  description = "The AKS cluster kubeconfig"
  sensitive   = true
}

output "aks_cluster_id" {
  value       = var.create_aks_cluster ? module.k8s[0].cluster_id : null
  description = "AKS resource ID for separately managed Azure role assignments; null when the module does not create AKS."
}

output "aks_cluster_name" {
  value       = var.create_aks_cluster ? module.k8s[0].cluster_name : null
  description = "The AKS cluster name"
}

output "aks_identity_client_id" {
  value       = var.create_aks_cluster ? module.k8s[0].aks_identity_client_id : null
  description = "The client ID of the AKS identity"
}

output "aks_identity_object_id" {
  value       = var.create_aks_cluster ? module.k8s[0].aks_identity_object_id : null
  description = "The object ID of the AKS identity"
}

output "workload_identity_client_id" {
  value       = var.create_aks_cluster ? module.k8s[0].workload_identity_client_id : null
  description = "The client ID of the Braintrust workload identity (used in Kubernetes service accounts)"
}

output "workload_identity_principal_id" {
  value       = var.create_aks_cluster ? module.k8s[0].workload_identity_principal_id : null
  description = "The principal ID of the Braintrust workload identity"
}

output "azure_tenant_id" {
  value       = data.azurerm_client_config.current.tenant_id
  description = "The tenant ID of the Azure subscription"
}

output "braintrust_org_name" {
  value       = var.braintrust_org_name
  description = "The name of the Braintrust organization"
}

output "front_door_endpoint_url" {
  value       = var.enable_front_door ? module.front_door[0].front_door_endpoint_url : null
  description = "The URL of the Azure Front Door endpoint"
}

output "front_door_endpoint_hostname" {
  value       = var.enable_front_door ? module.front_door[0].front_door_endpoint_hostname : null
  description = "The hostname of the Azure Front Door endpoint"
}

output "front_door_profile_id" {
  value       = var.enable_front_door ? module.front_door[0].front_door_profile_id : null
  description = "The ID of the Azure Front Door profile"
}

output "private_link_service_id" {
  value       = var.enable_front_door ? module.front_door[0].private_link_service_id : null
  description = "The ID of the Private Link Service"
}

output "sandbox_service" {
  description = "Sandbox Service details. Null unless enable_loop_runtime is true."
  value = var.enable_loop_runtime ? {
    endpoint                     = var.sandbox_service_drain ? null : module.sandbox_service[0].endpoint
    pki_vault_name               = module.sandbox_service[0].pki_vault_name
    cluster_name                 = module.sandbox_service[0].cluster_name
    worker_node_pool_name        = module.sandbox_service[0].worker_node_pool_name
    checkpoint_store             = module.sandbox_service[0].checkpoint_store
    client_tls_key_vault_secrets = module.sandbox_service[0].client_tls_key_vault_secrets
    loop_egress_gateway_ip       = module.sandbox_service[0].loop_egress_gateway_ip
    loop_egress_gateway_url      = module.sandbox_service[0].loop_egress_gateway_url
    loop_runtime_client_id       = local.sandbox_loop_runtime_client_id
    loop_runtime_principal_id    = local.sandbox_loop_runtime_principal_id
  } : null
}

output "sandbox_service_kubernetes" {
  description = "Sandbox Service cluster API endpoint and CA for the kubernetes.sandbox_service provider, which creates the installer Job. Authenticate with kubelogin. Null unless enable_loop_runtime is true."
  value       = var.enable_loop_runtime ? module.sandbox_service[0].kubernetes : null
}

output "loop_runtime_helm_values" {
  depends_on  = [azurerm_federated_identity_credential.loop_runtime, azurerm_role_assignment.loop_runtime_storage]
  description = "loopRuntime values for the braintrust Helm chart (cloud: azure). Merge after your existing values. Null unless enable_loop_runtime is true."
  value = var.enable_loop_runtime ? {
    loopRuntime = {
      enabled = !var.sandbox_service_drain
      # Run Loop Runtime from the same release as the workers.
      image = {
        tag = var.sandbox_service_version_tag
      }
      serviceAccount = {
        name          = var.workload_identity.service_accounts.loop_runtime
        azureClientId = local.sandbox_loop_runtime_client_id
      }
      sandbox = {
        dnsUrl = module.sandbox_service[0].endpoint
        image  = module.sandbox_service[0].sandbox_image
        egressGateway = {
          address      = module.sandbox_service[0].loop_egress_gateway_ip
          sourceRanges = [module.sandbox_service[0].nodes_subnet_cidr]
          url          = module.sandbox_service[0].loop_egress_gateway_url
        }
        azureKeyVaultTls = {
          keyVaultName         = module.sandbox_service[0].pki_vault_name
          clientCertSecretName = module.sandbox_service[0].client_tls_key_vault_secrets.client_cert
          clientKeySecretName  = module.sandbox_service[0].client_tls_key_vault_secrets.client_key
          serverCaSecretName   = module.sandbox_service[0].client_tls_key_vault_secrets.server_ca
        }
      }
    }
  } : null
}

output "workload_identity_configuration" {
  description = "Effective namespace and service account names. Match these in the application Helm release. Caller-managed identities must federate these subjects themselves."
  value       = var.workload_identity
}

output "aks_kubernetes" {
  description = "Host and base64 CA for a separately configured Kubernetes/Helm provider. Authenticate separately. Null for an external cluster or when AKS connection fields are unavailable."
  value       = var.create_aks_cluster ? module.k8s[0].kubernetes : null
  sensitive   = true
}

output "aks_oidc_issuer_url" {
  description = "OIDC issuer of the managed application AKS cluster, or null for an external cluster."
  value       = var.create_aks_cluster ? module.k8s[0].oidc_issuer_url : null
}

output "aks_workload_placement" {
  description = "Node selectors for application services and Brainstore, or null for an external cluster. Application resource requests and cache budgets remain caller decisions."
  value       = var.create_aks_cluster ? module.k8s[0].workload_placement : null
}

output "application_key_vault" {
  description = "Application vault and secret names for CSI synchronization. Contains references only. Existing vaults must be ARM resource IDs."
  value = {
    id   = local.key_vault_id
    name = reverse(split("/", local.key_vault_id))[0]
    secret_names = {
      function_key               = azurerm_key_vault_secret.function_secret.name
      brainstore_license_key     = local.brainstore_license_key_secret_name
      postgres_connection_string = module.database.postgres_connection_string_secret_name
      redis_connection_string    = module.redis.redis_connection_string_secret_name
      storage_connection_string  = module.storage.connection_string_secret_name
    }
  }
}

output "aks_gateway_api" {
  description = "Configured managed Gateway API and reserved public frontend references for a separate application stage. Null when unmanaged. No Gateway, DNS, certificate or load-balancer attachment is created here."
  depends_on  = [azurerm_network_security_rule.gateway_https]
  value = var.aks_gateway_api == null ? null : {
    enabled            = module.k8s[0].gateway_api.enabled
    gateway_class_name = module.k8s[0].gateway_api.gateway_class_name
    public_frontend = local.gateway_public_frontend == null ? null : {
      id                   = azurerm_public_ip.gateway[0].id
      name                 = azurerm_public_ip.gateway[0].name
      resource_group_name  = azurerm_public_ip.gateway[0].resource_group_name
      ip_address           = azurerm_public_ip.gateway[0].ip_address
      allowed_source_cidrs = sort(local.gateway_public_frontend.allowed_source_cidrs)
    }
  }
}

output "brainstore_license" {
  description = "Non-secret license binding for onboarding and rotation. The referenced secret is shared by Brainstore and the Loop worker installer."
  value = {
    key_vault_id       = local.key_vault_id
    secret_name        = local.brainstore_license_key_secret_name
    secret_resource_id = local.brainstore_license_key_secret_id
    revision           = var.brainstore_license_key_revision
    customer_managed   = var.existing_brainstore_license_key_secret_name != null
  }
}
