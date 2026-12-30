# Regional bootstrap example

**Design preview.** Review Deployment's workload IAM authority before enrolling
groups. Effective human access to workloads remains under review. See the
[module contract](../../modules/byoc-bootstrap/README.md) and
[access model and preview limits](../../managed-byoc-v2/README.md).

## Deployment only

Use this example at the agreed Git revision. Run Terraform from
`examples/byoc-bootstrap` with the repository layout intact so the local
module source resolves. Use the customer administrator's credentials.
Deployment can be installed without directory integration, engineer groups
or a new Entra application registration. Use the supplied provider lock file.
It includes AzAPI for the optional AKS checks. With no Observer cluster
targets, Terraform makes no AKS lookup for Observer.

1. Confirm the target Entra tenant, subscription, region and workload groups.
   Review the [standing permissions](../../managed-byoc-v2/permissions.md#deployment-assignment-map).
2. Prepare [administrator state](#bootstrap-state-prerequisite) and review
   the [regional inputs](#regional-inputs) privately.
3. [Plan, apply and register](#plan-apply-and-register) the two Deployment
   outputs. Keep human permissions disabled for this installation.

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

For a new Azure Blob backend, copy the templates below. Replace the
placeholders in `backend.hcl` with the existing administrator storage
location and a fresh key for this bootstrap. Authenticate with Entra and
confirm the administrator can access and lock blobs there. For subsequent
updates, reuse the same backend and key. A different backend requires its
own configuration.

```sh
cp backend.tf.example backend.tf
cp backend.hcl.example backend.hcl
```

## Regional inputs

Use the supplied regional variable file or copy
[`terraform.tfvars.example`](terraform.tfvars.example) to `terraform.tfvars`.
Review the values before use. Keep the completed file and backend settings
private. Supply credentials through the administrator's authenticated session.

| Input | What to verify |
| --- | --- |
| `tenant_id`, `subscription_id` | Set both explicitly for a new install. The example checks the provider against the selected subscription and any specified tenant. Older configurations may omit the tenant and retain provider selection. |
| `binding_name`, `location` | Use the agreed stable name and Azure region for this bootstrap. |
| `aws_token_issuer`, `aws_deployment_role_arn` | Braintrust supplies the exact issuer URL and full dedicated IAM role ARN for this region. Preserve case and path. The subject must be the IAM role ARN. The module sets the audience to `api://AzureADTokenExchange`. |
| `state_storage_account_name` | Choose a globally available name for the new workload state account, separate from the administrator backend. |
| `workload_resource_groups` | The template creates one group. Use stable keys. Only set `create = false` with an existing group name after reviewing all resources that Deployment would administer. |
| `protected_principal_ids` | Supply customer-tenant service principal **object IDs** whose direct role assignments Deployment must leave alone. Use an empty set only when there are no additional principals to protect. |

Review the full list with your directory administrator, including any retained
integrations. Application client IDs cannot identify these principals. No
directory lookup is performed. When `regional_support` is set, its three
service principal IDs are combined with this list. To retain their protections
when removing the support configuration, include those IDs explicitly before
removal. Deployment itself is always excluded. These
[conditions](../../managed-byoc-v2/permissions.md#assignment-conditions) limit
direct changes and cannot prevent indirect access through workload identities.

Provider registrations are an administrator prerequisite, not a subscription
grant to Deployment. The main functional module uses Resources, Authorization,
ManagedIdentity, Storage, Network, Compute, ContainerService,
KubernetesConfiguration, KeyVault, Cache, and DBforPostgreSQL. Human inspection
also requires Insights and ResourceHealth registrations. These are customer
administrator prerequisites, not new grants to Observer or Deployment.
Additional optional features, such as Loop deployment scripts, require their
own prerequisites.

## Plan, apply and register

For the Azure Blob example, initialize only after configuring the remote
backend. Review the plan before applying it. Confirm the identity, federation
claims, workload groups, storage destinations and scoped grants. A Deployment-only
installation should contain no human role definitions or assignments.

```sh
terraform init -backend-config=backend.hcl -lockfile=readonly
terraform validate
terraform plan -out=bootstrap.tfplan
```

Apply the reviewed plan. Verify the resulting assignment conditions in each
enrolled group against the complete list of protected IDs for both writes
and deletes. The new Deployment principal ID may only be known after apply.

```sh
terraform apply bootstrap.tfplan
```

Export only the two registration outputs. This example uses Bash and
`jq` and preserves the Terraform JSON output envelopes.

```bash
set -eo pipefail
umask 077
terraform output -json | jq -e '
  if .deployment_identity.value and (.workloads.value | length > 0)
  then {deployment_identity, workloads}
  else error("Missing Deployment registration outputs") end
' > bootstrap-outputs.json
```

Compare the tenant, subscription, issuer, subject, audience, workload scopes
and storage destinations with the approved configuration. Share the reviewed
file through the agreed authenticated channel. Keep administrator state,
plans and credentials private. Registration describes configured access.
Verify effective access separately before deployment.

Each plane uses `workloads.<plane>.state_backend` for its own infrastructure
state. Use a separate key for application state. See the
[Deployment guide](../../managed-byoc-v2/deployment.md#preview-package-and-execution)
for preview limits. Review the retirement plan before removing an enrollment.

## Directory-managed support

With human permissions enabled, each Observer group receives management
inspection in every enrolled resource group. Kubernetes access starts empty.
For definitions alone, leave `observer_groups` empty and omit `regional_support`
and `observer_aks_clusters`. See the
[human input contract](../../modules/byoc-bootstrap/README.md#human-permissions-preview).

After the directory administrator completes [delegation](../byoc-directory-integration/README.md#review-the-installation),
use the full `regional_support` value from that installation. Leave
`observer_groups` empty. Check the tenant and both groups with the directory
administrator. Keep the same reviewed directory and regional revision together.

The three principal IDs are customer directory **service principal object IDs**.
The bootstrap excludes them from Deployment's direct role assignment changes.
Verify the tenant, applications, groups, owners, effective PIM policy and
membership before assigning roles. IDs alone cannot verify those controls.

```hcl
enable_human_permissions = true
regional_support = {
  tenant_id                = "<customer-tenant-guid>"
  observer_group_id        = "<observer-group-guid>"
  diagnostics_group_id     = "<diagnostics-group-guid>"
  assignments_principal_id = "<assignment-service-principal-object-guid>"
  enrollment_principal_id  = "<enrollment-service-principal-object-guid>"
  callback_principal_id    = "<callback-service-principal-object-guid>"
}
observer_aks_clusters = {}
diagnostics_targets   = {}
```

**Earlier installations.** This input requires exactly the six keys above.
The old `activation_principal_id` represented a different application.
Do not rename its value or combine the old and new outputs. Follow the
[directory migration guidance](../../modules/byoc-directory-integration/README.md#existing-installations)
and retain any previous service principal exclusions explicitly.

**Suspending regional access.** Preserve all three IDs and any other retained
principals in `protected_principal_ids` before clearing `regional_support`.
Remove Diagnostics and Observer cluster targets and leave `observer_groups`
empty. Keep the human definitions enabled while removing grants. Check both
write and delete exclusions and verify effective access across all regions
that share the groups. Review active sessions separately.

### Grant access after deployment

Review each existing cluster with its administrator. Verify the tenant,
cluster identity, admin groups, inherited permissions, Kubernetes bindings
and network path. The administrator running Terraform needs permission to
read the cluster. See the [AKS checks and limits](../../managed-byoc-v2/permissions.md#permission-choices-and-limits).

Add approved clusters and Diagnostics targets to the same regional bootstrap.
For example, replace the two empty maps with the following values.

```hcl
observer_aks_clusters = {
  application = { plane = "default", name = "my-cluster" }
}
diagnostics_targets = {
  application = { plane = "default", kind = "aks", name = "my-cluster", namespace = "braintrust" }
  database    = { plane = "default", kind = "postgres", name = "my-postgres" }
}
```

Plan and apply with the original backend and key. Review
`human_access.observer_assignments` for each group. Kubernetes grants must
name the exact cluster. Every configured Observer group receives access to
all listed clusters. A Diagnostics namespace grant alone does not give the
engineer permission to retrieve cluster connection settings.

[Target bindings](support.tf) accept `aks`, `postgres`, `redis`, `redis_enterprise`,
`front_door` and `dedicated_logs`. Verify log workspace dedication separately.
Scopes derive from enrolled workload groups. Each binding persists until removed.
Review `diagnostics_assignments` across every participating region. Each active
member receives **all** targets bound to the same group. New Diagnostics targets
require a customer configuration update.

### Upgrade an earlier Observer installation

1. Use the updated example, module and provider lock together. Preserve the
   existing backend, group inputs and protected principals. Start with
   `observer_aks_clusters = {}`.
2. Review and apply removal of the old resource-group Kubernetes assignments.
   Verify removal in Azure, including any equivalent inherited or external
   permissions. Review previously issued credentials and active sessions with
   the cluster administrator. Updating source alone changes no existing grants.
3. [Add reviewed clusters](#grant-access-after-deployment) in a separate plan.
   Remove the target and verify withdrawal before replacing a cluster or
   changing its authentication settings. Recheck before restoring access.
