# Regional bootstrap example

**Design preview.** Review Deployment's workload IAM authority before enrolling
groups. Effective human access to workloads remains under review. See the
[module contract](../../modules/byoc-bootstrap/README.md) and
[access model and preview limits](../../managed-byoc-v2/README.md).

Run bootstrap as the customer administrator before any Deployment operation.
Configure the exact AWS outbound federation issuer and source role that
Braintrust supplies. Braintrust enables federation in its source account.

## Bootstrap state prerequisite

Choose and configure a **customer-managed remote Terraform state backend** in
this Terraform root before running `terraform init`. Use an existing durable
backend or provision the required state bucket/container first. For Azure Blob,
the storage account and container must already exist. Backend selection and
provisioning are left to the customer.

This example leaves backend configuration to you; running it without configuring
a remote backend uses Terraform's local-state default. **Local state is not a
supported customer setup.** Preserve the remote state and backend configuration
so a future administrator can update the same bootstrap when groups,
permissions, or trust change.

The bootstrap backend must remain separate from the data-plane state containers
this module creates and outside Deployment's administration and access. See the
[bootstrap state requirements](../../modules/byoc-bootstrap/README.md#bootstrap-state).

## Configuration and apply

```hcl
subscription_id            = "<subscription-guid>"
binding_name               = "customer-eastus2"
location                   = "eastus2"
aws_token_issuer           = "https://<issuer>.tokens.sts.global.api.aws"
aws_deployment_role_arn    = "arn:aws:iam::<account>:role/<source-role>"
state_storage_account_name = "<globallyuniquename>"
workload_resource_groups = {
  default = {}
  staging = { name = "customer-bt-staging", create = false }
}
```

The regional bootstrap installs all [Deployment permissions](../../managed-byoc-v2/permissions.md#deployment-assignment-map)
and safeguards together. Human permissions are disabled by default. To install
the human role definitions without binding engineers, use an empty Observer map.

```hcl
enable_human_permissions = true
observer_groups         = {}
```

For managed support, [supply the directory output](#directory-managed-support).
The preview switch controls installation. Enrolled engineers use Observer
without per-use approval. For standalone configuration, `observer_groups` binds
existing customer Entra groups to both Observer roles in every enrolled
group, including future clusters. See the
[human input contract](../../modules/byoc-bootstrap/README.md#human-permissions-preview).
`human_access` exports definition and Observer assignment identifiers.

Provider registrations are an administrator prerequisite, not a subscription
grant to Deployment. The main functional module uses Resources, Authorization,
ManagedIdentity, Storage, Network, Compute, ContainerService,
KubernetesConfiguration, KeyVault, Cache, and DBforPostgreSQL. Human inspection
also requires Insights and ResourceHealth registrations. These are customer
administrator prerequisites, not new grants to Observer or Deployment.
Additional optional features, such as Loop deployment scripts, require their
own prerequisites.

```bash
# Configure your customer-managed remote backend in this root first.
terraform init
terraform plan -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
terraform output -json > bootstrap-outputs.json
```

Keep the output file in a trusted location; it configures the Deployment
identity and approved scopes even though it contains no secrets. Set up each
plane's backend from `workloads.<plane>.state_backend` when preparing its
separately qualified deployment configuration. Bootstrap permissions alone do
not provide a complete data-plane installation. See the
[Deployment guide](../../managed-byoc-v2/deployment.md#preview-package-and-execution).
Bootstrap updates add groups and their state and operation-record destinations.
Review the retirement plan before removing a group or transferring ownership.

## Directory-managed support

For the [directory integration](../../modules/byoc-directory-integration/README.md)
pass the full `regional_support` output in place of `observer_groups`.
The three principal IDs are customer directory **service principal object IDs**.
The bootstrap excludes them from Deployment's direct role assignment changes.
Verify the tenant, applications, groups, owners, effective PIM policy and
membership before assigning roles. IDs alone cannot verify those controls.
All enrolled clusters must use Entra authentication, Azure RBAC for Kubernetes
and disabled local accounts before exposing Observer.

```hcl
enable_human_permissions = true
regional_support = {
  tenant_id                = "<customer-tenant-guid>"
  observer_group_id        = "<observer-group-guid>"
  diagnostics_group_id     = "<diagnostics-group-guid>"
  assignments_principal_id = "<assignment-service-principal-object-guid>"
  activation_principal_id  = "<interactive-service-principal-object-guid>"
  callback_principal_id    = "<callback-service-principal-object-guid>"
}
diagnostics_targets = {}
```

This grants standing Observer access across enrolled groups. Diagnostics
has no workload access until the customer binds targets.
After deployment, add approved resources to `diagnostics_targets` and reapply
the same regional bootstrap. For example, replace the empty map with

```hcl
diagnostics_targets = {
  application = { plane = "default", kind = "aks", name = "my-cluster", namespace = "braintrust" }
  database    = { plane = "default", kind = "postgres", name = "my-postgres" }
}
```

[Target bindings](support.tf) accept `aks`, `postgres`, `redis`, `redis_enterprise`,
`front_door` and `dedicated_logs`. Verify log workspace dedication separately.
Scopes derive from enrolled workload groups. Each binding persists until removed.
Review `diagnostics_assignments` across every participating region. Each active
member receives **all** targets bound to the same group. New Diagnostics targets
require a customer configuration update.
