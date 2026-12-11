# Regional managed BYOC bootstrap

[Access model](../../managed-byoc-v2/README.md) · [Deployment permissions](../../managed-byoc-v2/deployment.md)

This Terraform submodule creates the customer-owned regional bootstrap used by
Braintrust Deployment. It is distributed in the Azure data-plane repository and
runs separately, before the data-plane root module, with customer administrative
credentials and its own state.

**Preview:** Deployment has sandbox functional and security evidence, including
accepted additional IAM authority inside enrolled workload groups. Customer
rollout and final infrastructure qualification remain in progress. The native
Deployment package is an explicit opt-in. Human definitions and optional
standing Observer bindings have a separate opt-in; live human authorization,
workforce integration, and Diagnostics activation/expiry remain unqualified.

## Created resources

- A protected bootstrap resource group and Deployment managed identity with
  exact source federation trust.
- Customer-selected workload resource groups, either created by bootstrap or
  enrolled by reference to existing groups.
- One regional storage account with separate state and operation-record
  containers for each data plane.
- Workload infrastructure, container data, and operation-record grants; enabling
  the Deployment package adds runtime IAM, workload data/AKS grants, and native
  role-content Policy.
- Optional human role definitions and standing Observer group assignments when
  the independent human package is enabled. Diagnostics has no assignments here.

The root data-plane module does not call this bootstrap. Its own Terraform state
must stay in a different customer-controlled backend outside Deployment access.
The module consumes its bundled [custom permission JSON, Policy rule, and
condition template](permissions/README.md). Terraform supplies names, IDs, scopes,
and assignments; callers do not maintain a second copy of the permissions. The
JSON outputs passed to deployment contain identity, scope, and backend
configuration, not role definitions or credentials.

## Bootstrap state

Before the first bootstrap apply, configure a **durable, customer-managed remote
Terraform state backend**. The customer chooses the backend and either uses an
existing state service or provisions the required storage, such as an Azure
Blob storage account and container. Backend provisioning and configuration are
the customer's responsibility.

Retain the bootstrap state and its backend configuration for future updates,
including adding workload groups, changing permissions, and updating identity
trust. Local state is not a supported customer setup: bootstrap must remain
maintainable beyond the machine or person that first applied it.

Keep this backend separate from data-plane state and outside Deployment's
administration and access. Observer and Diagnostics should have no bootstrap
state access either. The storage created by this module holds data-plane state
and operation records; it is not the bootstrap's own backend. See the
[bootstrap example](../../examples/byoc-bootstrap/README.md#bootstrap-state-prerequisite)
for the configuration prerequisite.

## Inputs and enrollment

Required inputs are `binding_name`, `location`, `aws_token_issuer`,
`aws_deployment_role_arn`, and `state_storage_account_name`. Braintrust supplies
the exact federation values. Use a distinct binding for each regional bootstrap.

`workload_resource_groups` is keyed by stable data-plane IDs. Each entry accepts
`name` and `create` (default `true`). Existing groups need their exact name and
`create=false`. Each plane must use a distinct group; enrolling the bootstrap
group is rejected. The default map retains one plane named `default`.

```hcl
workload_resource_groups = {
  default = {}
  staging = { name = "customer-braintrust-staging", create = false }
}
enable_deployment_permissions = true
```

Customer bootstrap updates enroll additional groups. Runtime roles remain
dynamic and do not require a bootstrap inventory of expected role IDs.
`protected_principal_ids` adds exclusions from direct Deployment role assignments;
it does not constrain every indirect grant available through workload authority.

## Human permissions preview

`enable_human_permissions` defaults to `false` independently of the Deployment
package. Enabling it creates five customer-owned Observer/Diagnostics role
definitions from the bundled [human JSON permission files](permissions/roles/human/README.md).

```hcl
enable_human_permissions = true
observer_groups         = {} # Definitions only; no human access assigned.
```

To install standing Observer access, supply existing customer-tenant Entra group
object IDs under stable labels:

```hcl
observer_groups = {
  engineers = "<customer-tenant-group-object-guid>"
}
```

Each supplied group receives both Observer components in every enrolled workload
group, including existing and future AKS clusters in those groups. Use the same
approved groups in each regional bootstrap for cross-region coverage. The map
accepts group object IDs, not application/client IDs; this module creates no
directory identities, membership, or federation. Group provisioning and
membership are customer-approved prerequisites. Supplying groups while the
human package is disabled is rejected.

Bootstrap runs before AKS: no cluster IDs or namespace inventory is required for
these Observer bindings. Cluster use still requires Entra integration, Azure
RBAC authorization, disabled local accounts, and the appropriate network path.
These AKS prerequisites apply to every current/future cluster in an enrolled
group; a non-Entra cluster must not be exposed through group-level Observer
credential retrieval. `Microsoft.ResourceHealth` and `Microsoft.Insights`
registration are customer-administrator prerequisites for inspection.
Observer does not include pod specifications, ConfigMaps, logs, or exec. See the
[capability/scope map](../../managed-byoc-v2/permissions.md#human-profiles) for the
included metadata and limits.

Diagnostics gets **definitions only**. This module accepts no Diagnostics
principal and installs no permanent Diagnostics grant. The future temporary
activation workflow must enforce the approved resource/namespace scopes,
authorization, the two-hour maximum request, and grant removal. JSON and
ordinary role definitions do not implement expiry. The log role targets the
`ContainerLogV2` table in an approved dedicated Log Analytics workspace; it grants
no AKS resource-context or namespace-based log isolation. Shared-workspace
filtering remains separate qualification.

All human definitions retain the bootstrap group in their assignable scopes;
no human assignment is made there. Deployment's direct assignment condition
excludes those role IDs when enabled. The accepted indirect workload IAM limit
still applies. Role creation and group-bound Observer permissions have a limited
sandbox pass. Named human sign-in, Diagnostics operations/log queries, activation,
and expiry require separate qualification before operational use.

## Outputs and deployment

The `deployment_identity` output describes the configured identity and trust.
The `workloads` map supplies each plane's group, backend, and operation-record
destination. Singular scope/backend outputs are compatibility aliases for the
`default` key and are null when it is absent.

`human_access` exposes the enabled flag, role definition resource IDs/GUIDs and
assignable scopes, and optional Observer assignment IDs/scopes. It explicitly
reports that Diagnostics activation is not implemented; it contains no credentials.

Run the [bootstrap example](../../examples/byoc-bootstrap/README.md) and retain
its non-secret outputs in a trusted location. Braintrust uses the selected
plane's outputs for the separate [deployment configuration](../../examples/byoc-deployment/README.md).
The output file determines the approved identity and targets and should be
protected from unauthorized modification.

## Permissions and important limits

The [permission guide](../../managed-byoc-v2/permissions.md) is the complete grant
map, including Microsoft built-in definitions and assignment conditions. Baseline
infrastructure and state grants are installed independently of `enable_deployment_permissions`; the complete runtime IAM and
workload data/AKS package requires that opt-in.

Deployment receives no subscription-wide infrastructure/IAM assignment. It can
administer all enrolled groups and their designated state containers. The native
role-ID exclusions and content Policy are safeguards, with no general IAM ceiling
inside an enrolled group. See the [accepted workload IAM limit and Microsoft reference](../../managed-byoc-v2/dynamic-runtime-iam.md#workload-iam-limits).
Shared-subscription use and dependencies outside enrolled groups require review
and qualification of inherited access and any additional grants.

Storage uses Entra authorization, disabled shared keys, versioning, and 30-day
Blob/container soft deletion. The current profile exposes a public HTTPS
endpoint. Deployment can modify/delete its state and overwrite operation records;
these destinations are not immutable audit storage.

## Retirement and maintenance

Managed workload groups and state/record resources use Terraform destruction
protection. Removing a map entry requires an explicit retirement and retention
review. Retire the data plane, preserve required history, and then review grant
removal and retained resource ownership before updating enrollment. Switching a
managed group to `create=false` requires an ownership/state handoff.

Before disabling the human package or removing groups from definition scopes,
close/remove any external active or eligible Diagnostics assignments that refer
to those definitions. Azure refuses role deletion while referencing assignments
remain. Removing an `observer_groups` entry removes that group's bootstrap-owned
Observer assignments; other effective grants and issued sessions need separate
review.

Use customer administrative access for bootstrap maintenance. Provider/service
registrations, quota changes, and changes to approved scopes are not delegated
to Deployment. Contributor and data grants remain broad within workload scopes;
their acceptance does not imply data isolation from deployment automation.

Developer checks and sandbox evidence are indexed in the
[maintainer guide](../../managed-byoc-v2/development/README.md).
