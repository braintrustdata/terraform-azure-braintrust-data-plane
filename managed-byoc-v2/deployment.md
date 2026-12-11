# Deployment permissions and bootstrap ownership

[Back to overview](README.md#start-here)

Deployment is the customer-owned managed identity used by Braintrust automation
to provision, update, and retire data-plane infrastructure and apply application
releases. It is a privileged workload administrator. The preview implements
this permission package as an explicit bootstrap opt-in; production integration
and final infrastructure qualification remain in progress.

## Bootstrap and data-plane ownership

| Owner | Resources and authority |
| --- | --- |
| Customer bootstrap administrator | Regional bootstrap group, Deployment identity and trust, initial role definitions and grants, state-account configuration, workload-group enrollment, and customer governance |
| Deployment automation | Infrastructure, application releases, runtime managed identities and federation, custom roles, and assignments inside enrolled workload groups |
| Customer directory administrator | Directory trust, external-user lifecycle, Conditional Access, and future human support integration |
| Customer recovery administrator | Independent access recovery, revocation, bootstrap changes, and final retirement |

Bootstrap is a separate Terraform submodule in this repository. It runs before
the data-plane root module and uses separate state. The data-plane module does
not call bootstrap or manage its own initial permissions. See the
[bootstrap module](../modules/byoc-bootstrap/README.md) for inputs and outputs.

One regional bootstrap can create or enroll multiple workload resource groups.
Additional groups require a customer bootstrap update. Each data plane has an
independent state container and operation-record destination. The Deployment
identity can access all enrolled groups and their designated state containers.

## Permission reference

The following grants describe the enabled Deployment package. The exact source
is the bootstrap's [infrastructure grants](../modules/byoc-bootstrap/main.tf),
[runtime IAM and workload grants](../modules/byoc-bootstrap/deployment_permissions.tf),
and [state and operation-record grants](../modules/byoc-bootstrap/state.tf).
Role definitions are authored in Terraform; customers do not maintain separate
JSON role documents to install this bootstrap.

| Area | Grant | Effective access |
| --- | --- | --- |
| Workload infrastructure | Contributor at every enrolled workload group | Broad lifecycle and configuration management; excludes direct IAM writes from this particular role |
| Runtime role definitions | Custom role-authoring role at enrolled groups | Create, edit, and remove dynamic runtime definitions, subject to native scope and Policy checks |
| Runtime assignments | Conditioned assignment-management role at enrolled groups | Manage service-principal assignments, excluding direct grants to protected principals and listed privileged/bootstrap roles |
| Blob data | Storage Blob Data Contributor at enrolled workload groups | Read, write, and delete workload Blob data |
| Keys | Key Vault Crypto Officer at enrolled workload groups | Manage keys and cryptographic operations |
| Secrets | Key Vault Secrets Officer at enrolled workload groups | Read and manage workload secrets |
| AKS | Azure Kubernetes Service RBAC Cluster Admin at enrolled workload groups | Administer Kubernetes resources for deployment operations |
| Deployment state | Storage Blob Data Contributor at designated state containers | Read, write, delete, and coordinate Terraform state |
| Operation records | Custom writer at designated record containers | Write/add records without a direct blob read/delete grant; overwriting remains possible |

Role definitions are subscription resources, but Deployment's management grants
are assigned at enrolled groups and designated containers. There is no
subscription-wide grant to create arbitrary groups or administer the subscription.
AKS manages its node infrastructure through the cluster's own platform identity;
it does not make the node group part of the bootstrap group.

## Workload IAM authority

Native role-content Policy rejects specified unsafe runtime-role writes.
Assignment conditions restrict direct recipients and listed role IDs. These are
useful safeguards, but an existing privileged custom role assignable in a
workload group can still provide additional IAM authority through a runtime
identity. The MVP accepts this authority inside enrolled groups.

Microsoft documents the [custom-role gap in role-ID exclusions](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles).
There is no general permission ceiling on every identity that Deployment can
use. The [workload IAM guide](dynamic-runtime-iam.md) explains the scope and
consequences, including the limits of independent human-approval controls.

Protected bootstrap identity/trust, bootstrap-state access, and administration
of unapproved groups remain outside the intended delegation. Workload state
access in the bootstrap storage account is an explicit container-scoped grant.
Other assignments or service identities can change effective access and require
review when the environment changes.

## State and operation records

Bootstrap creates one regional storage account with separate per-plane state
and operation-record containers. Its own Terraform backend must live elsewhere
under customer control, outside Deployment's workload access.

The account uses Entra authorization, disabled shared keys, versioning, and
30-day Blob/container soft deletion. Its current network profile exposes a
public HTTPS endpoint. Private-network deployment requires a reviewed connection
and DNS path for both state and infrastructure operations.

State may contain generated credentials, licenses, and encryption material.
Deployment deliberately reads and modifies it. Record-writing permissions and
retention features do not provide immutable audit storage. Customers needing
independent archival must configure and validate that separately.

## Permission changes and retirement

Runtime roles change with the data-plane module. Ordinary releases do not require
a customer-maintained inventory of role IDs. A new enrolled group, broader
bootstrap permission, external shared resource, or different trust relationship
requires a reviewed customer bootstrap update.

Review the retention plan before retiring a data plane. Preserve required data,
backups, state, and records; then remove its enrollment and associated grants
through the customer bootstrap. Managed groups and deployment storage have
Terraform destruction protection, so retirement requires an explicit ownership
and retention review. Do not use blanket bootstrap-group deletion.
