# Regional bootstrap example

**Bootstrap preview.** The native workload IAM tradeoff is accepted for the MVP;
customer rollout and human-access qualifications remain open. See the
[module contract](../../modules/byoc-bootstrap/README.md) and
[qualification record](../../managed-byoc-v2/development/functional-qualification.md).

Run bootstrap as the customer administrator before any Deployment operation.
Configure the exact AWS outbound-federation issuer and source role; enable
outbound federation in the Braintrust source account independently. This example
does not manage AWS.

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
fixture_workload_key          = "default"
enable_deployment_permissions = true
create_boundary_fixtures      = false
```

The human package is disabled by default. To review its installation without
binding engineers, add:

```hcl
enable_human_permissions = true
observer_groups         = {}
```

An optional `observer_groups` map binds existing customer-tenant Entra groups to
both Observer roles in every enrolled group, including future clusters. See the
[human input contract](../../modules/byoc-bootstrap/README.md#human-permissions-preview).
Diagnostics receives definitions only; this example provides no activation,
expiry, or workforce federation setup. `human_access` exports the definition
and optional Observer assignment identifiers.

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
plane's backend from `workloads.<plane>.state_backend`, then run the
[Deployment example](../byoc-deployment/README.md) through the executor.
Bootstrap updates add groups and their state/evidence destinations. Removing
enrollment or changing resource ownership requires the module's explicit
retirement process and a reviewed plan.

Inert Observer/Diagnostics/Support Activation fixtures remain optional test
targets. They are not implemented human profiles. The Deployment-only security
pass used inert protected targets; this does not qualify actual human access
profiles or their expiry behavior.
