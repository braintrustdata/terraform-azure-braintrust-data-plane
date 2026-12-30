# Braintrust Data Plane for Azure

This Terraform module deploys the Braintrust data plane on Azure. It creates all the necessary core infrastructure to run Braintrust in your own Azure subscription.


## Supported Terraform and provider versions

Terraform **1.10.0 or newer**, AzureRM **5.15.0 or newer within 5.x**, and AzAPI
**2.14.0 or newer within 2.x** are required.
Development uses Terraform **1.17.3**; CI checks both the minimum and development
versions with reviewed provider lock files. See [version compatibility](docs/version-compatibility.md)
for upgrade guidance and qualification results.

## Resources

This module creates the following resources by default:
- Virtual Network
- Azure Key Vault for encryption and secrets management
- Azure Database for PostgreSQL
- Azure Cache for Redis
- Azure Storage Account for blob storage
- AKS Kubernetes Cluster
- Azure Front Door for ingress to the API service

The VNet and AKS cluster can be optionally disabled so you can bring your own network and cluster.

## Managed Gateway API ingress

The optional `aks_gateway_api` profile prepares module-created AKS for a separate
application deployment. It enables AKS-managed Gateway API and can reserve a public
IPv4 with a scoped HTTPS subnet rule. It is disabled by default. See
[Gateway API setup and lifecycle](docs/gateway-api.md) for configuration, the
application output contract and removal ordering.

## How to use this module

### 1. Copy the example directory to a new directory in your own repository
```bash
cp -r terraform-azure-braintrust-data-plane/examples/default <path-in-your-git-repo>/braintrust-data-plane
```

The example uses `source = "../.."` so running it in this checkout always tests
the matching module. **When copying it out of the repository**, replace that
line in `main.tf` with a Git source pinned to the same commit or release tag.
Use `git -C terraform-azure-braintrust-data-plane rev-parse HEAD` to get the
commit of a published checkout.

```hcl
source = "git::https://github.com/braintrustdata/terraform-azure-braintrust-data-plane.git?ref=<commit-or-tag>"
```

### 2. Modify terraform files to match your environment and needs

Loop is enabled by default through `enable_loop_runtime = true`. Supply
`sandbox_service_version_tag` for the same release as your Helm application
images and configure the sandbox Kubernetes provider. Terraform provisions a
dedicated AKS cluster, workers, storage and private endpoints. Deploy Loop
Runtime with the generated `loop_runtime_helm_values` in the Helm step.

Set `enable_loop_runtime = false` before provisioning to omit Loop. Upgrades
from a configuration without Loop need that explicit setting to avoid adding
its infrastructure. See [Sandbox Service setup and removal](modules/sandbox-service/README.md).


* `provider.tf` should be modified to use your Azure subscription and tenant.
* `terraform.tf` should be modified to use the remote backend that your company uses. Typically this is an Azure Blob Storage.
* `main.tf` should be modified to match your environment and needs. It is preconfigured for a production-sized deployment.
  * Optional: If you want to deploy into an existing resource group, set `existing_resource_group_name`. When set, the module will not create a resource group.
* Choose the [license source](docs/licensing.md). Managed BYOC should pass a customer-populated secret in an existing application vault through `key_vault_id` and `existing_brainstore_license_key_secret_name`. Standalone deployments can still set the sensitive `brainstore_license_key` input. Loop needs a real license before the infrastructure installer runs. The same key is used by Brainstore and worker telemetry.
* Set `enable_front_door` in `main.tf` to false. Front Door will be enabled later below.
* For a caller-managed Loop Runtime identity, set `create_loop_runtime_identity = false` and supply both `sandbox_loop_runtime_principal_id` and `sandbox_loop_runtime_client_id`. This also supports identities created in the same Terraform apply. Configure their federation and blob permissions separately. Omitting the switch retains automatic selection for existing configurations with plan-known IDs.
* The Terraform caller needs key and secret access to the application Key Vault before the first apply. Subscription Owner alone does not grant data access. Supply access separately or set `grant_terraform_key_vault_administrator = true` together with `terraform_key_vault_administrator_principal_id` to grant a pinned deployment principal Key Vault Administrator on a module-created application vault. Keep that object ID identical across CI and developer applies. Leave the grant off for existing access or a caller-provided vault. Preview users who already enabled the grant must set the principal ID currently recorded in state to preserve it. Each Terraform runner still needs its own data access, directly or through a group.
* For Loop, follow the [Sandbox Service setup](modules/sandbox-service/README.md) before applying. The sandbox cluster and private TLS vault are optional. Deployments without Loop need no Kubernetes provider configuration.

### 3. Initialize and apply to create the base infrastructure

```bash
terraform init
terraform apply
```

Deployment takes approximately **15-20 minutes**.

### 3.1. PostgreSQL initialization

The example enables AzureRM's `restart_server_on_configuration_value_change`
feature. Terraform configures the extension allowlist, preloads `pg_cron`, then
sets its database. The provider waits for static-setting restarts before the
application connection secret is published. No separate restart command is
required for a fresh deployment using this provider configuration.

A child module cannot set the caller's provider features. Configure your root
as shown in [the example](examples/default/provider.tf). Review static-setting
changes for downtime. An earlier deployment with a pending restart needs
operator recovery even when the next Terraform plan is empty. See
[PostgreSQL initialization](docs/postgresql-initialization.md) for recovery and
remaining live qualification.

### 4. Connect to your AKS cluster

For managed Entra sign-in, Azure RBAC authorization, and local-account controls,
see [AKS authentication](docs/aks-authentication.md). Authentication is opt-in;
existing configurations retain their current behavior. This configuration is
separate from pod Workload Identity.

```bash
az aks get-credentials --resource-group braintrust --name braintrust-aks
kubectl get nodes
```

### 5. Configure Helm Values
Review the Helm [README.md](https://github.com/braintrustdata/helm/tree/main/braintrust) and [`values.yaml`](https://github.com/braintrustdata/helm/blob/main/braintrust/values.yaml). Create your own `helm-values.yaml` file with your own overrides as needed.

Use `terraform output -json application_key_vault` from the example to configure
CSI. Map `secret_names.brainstore_license_key` to `BRAINSTORE_LICENSE_KEY`,
including when the supplied secret has a custom name. See the
[application interface](docs/application-interface.md) for the other mappings.

Use the Terraform outputs to populate the Helm chart's Azure object storage configuration. Run `terraform output helm_object_storage_values` to get the values:

```yaml
cloud: "azure"

objectStorage:
  azure:
    storageAccountName: "<from terraform output>"
    brainstoreContainer: "<from terraform output>"
    responseContainer: "<from terraform output>"
    codeBundleContainer: "<from terraform output>"
```

Set the `api` service to `LoadBalancer` type and set the `annotations` to create an internal load balancer for the API service.

```yaml
api:
  service:
    type: LoadBalancer
  annotations:
    service:
      service.beta.kubernetes.io/azure-load-balancer-internal: "true"
```

### 6. Deploy the Braintrust Helm chart

```bash
helm install braintrust \
  oci://public.ecr.aws/braintrust/helm/braintrust \
  --namespace braintrust \
  --create-namespace \
  --version <version> \
  --values helm-values.yaml
```

### 7. Configure Front Door

After the Helm chart is deployed, you will need to enable Front Door to allow external traffic to the API service.
```bash
# Find the IP address of the internal load balancer generated by AKS for the API service
lb_ip_address=$(
  kubectl get service braintrust-api -n braintrust -o jsonpath='{.status.loadBalancer.ingress[0].ip}'
)
# Find the resource ID of the internal load balancer frontend IP configuration.
# Select the frontend by its IP: the load balancer can have other frontends, such as
# Loop's egress gateway when enable_loop_runtime is true.
az network lb list \
  --query "[].frontendIPConfigurations[?privateIPAddress=='$lb_ip_address'][].{
     LB_IPAddress: privateIPAddress,
     LB_FrontendIPConfigId: id
  }" -o table
```

Update `main.tf` to the values returned by the above command and enable Front Door.

```hcl
enable_front_door = true
front_door_api_backend_address = "<LB_IPAddress>"
front_door_load_balancer_frontend_ip_config_id = "<LB_FrontendIPConfigId>"
```

### 8. Manually approve the private link service in the Azure portal

Unfortunately, due to a limitation of Azure Front Door and Terraform, you must manually approve the private link service in the Azure portal.

The private link service will be named `<deployment-name>-aks-api-pls`.

### 9. Apply Terraform to enable Front Door

```bash
terraform apply
```

Front Door will often take up to 45 minutes to be fully deployed and available even after your terraform apply is complete. Visiting `https://<your-front-door-endpoint-hostname>/` should return a 200 OK response.

## AKS identity permissions

See [AKS platform and workload identities](docs/aks-platform-identity.md) for the
resource-group management grant, application identity wiring, and upgrade guidance.

See [application Key Vault networking](docs/key-vault-networking.md) for optional firewall rules, executor connectivity and private access.

See [workload identity names](docs/workload-identity.md) for namespace and service account customization.

See the [application deployment interface](docs/application-interface.md) for AKS connection fields, secret references, placement and the remaining Helm/ingress handoff.
