# Regional bootstrap example

**Isolated functional preview. Security acceptance remains deferred.** See the
[module contract](../../modules/byoc-bootstrap/README.md) and
[qualification record](../../managed-byoc-v2/functional-qualification.md).

Run bootstrap as the customer administrator before any Deployment operation.
Use separate customer-controlled bootstrap state. Configure the exact AWS
outbound-federation issuer and source role; enable outbound federation in the
Braintrust source account independently. This example does not manage AWS.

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

Provider registrations are an administrator prerequisite, not a subscription
grant to Deployment. The main functional module uses Resources, Authorization,
ManagedIdentity, Storage, Network, Compute, ContainerService,
KubernetesConfiguration, KeyVault, Cache, and DBforPostgreSQL. Additional optional
features, such as Loop deployment scripts, require their own prerequisites.

```bash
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
targets. They are not implemented human profiles. Their cloud mutation/denial
matrix is explicitly deferred; creating ordinary resources as Deployment does
not qualify that security boundary.
