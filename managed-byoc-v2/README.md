# Azure managed BYOC access model

This package describes Braintrust's Azure access model and customer controls
for managed BYOC. It is a security and architecture reference. The regional
bootstrap is a separate Terraform module distributed in this repository.

**Preview:** Deployment is implemented and has been exercised in a sandbox.
Customer rollout qualification is still in progress. Observer/Diagnostics
definitions and optional standing Observer group assignments are available
through a separate opt-in. Live human authorization, workforce integration,
and Diagnostics activation/expiry remain unqualified. Observer's permission
definitions and group delivery have a limited sandbox test-principal pass.
See the [human permission map](permissions.md#human-profiles).

Braintrust operates the data plane; the customer owns the Azure tenant,
subscription, bootstrap, deployment state, and audit destinations. The customer
selects the resource groups that Braintrust may administer. A regional bootstrap
can support multiple data planes; each additional region requires its own
bootstrap. An Azure subscription is not inherently a regional resource.

For the operating model and shared responsibilities, see
[Braintrust BYOC](https://docs.braintrust.dev/admin/deployment/byoc).

## Start here

| To review | Read |
| --- | --- |
| Role capabilities and trust limits | This page |
| Deployment permissions, state, and bootstrap ownership | [Deployment guide](deployment.md) |
| Exact custom permissions, built-in roles, scopes, and conditions | [Permission guide](permissions.md) |
| Trusted automation identity and named engineer access | [Identity guide](identity.md) |
| Azure scopes and runtime IAM safeguards | [Workload IAM guide](dynamic-runtime-iam.md) |
| Planned temporary human operations | [Diagnostics guide](diagnostics.md) |
| Terraform inputs, outputs, and setup | [Bootstrap module](../modules/byoc-bootstrap/README.md) |

## From review to deployment

1. Review the access model with Braintrust. Select the subscription, region,
   workload groups, deployment storage, and network access required for the
   intended configuration. Confirm service registrations and capacity quotas.
   Choose and configure a customer-managed remote Terraform backend for bootstrap;
   provision its storage first if an existing backend is not available.
2. Run the regional bootstrap using customer administrative credentials and
   its separate remote state backend. It creates the protected
   Deployment identity, federation trust, storage, and initial scoped grants,
   and creates or enrolls the selected workload groups.
3. Provide the non-secret bootstrap outputs to Braintrust for registration and
   verification. The outputs identify the trusted identity, approved scopes,
   and per-plane state and operation-record destinations.
4. Braintrust deploys and operates each data plane using a reviewed Terraform
   module and Helm chart version through the registered Deployment identity.

Bootstrap must run first. Applying the data-plane module does not create or
update its own bootstrap. New workload groups require a customer bootstrap
update; ordinary releases manage runtime identities and roles within enrolled
groups. Changes to bootstrap permissions require customer review and application.

## Roles and access

| Profile | Purpose | Access and availability |
| --- | --- | --- |
| Deployment | Automated infrastructure and application lifecycle | Privileged workload administration, required service data, deployment state, and operation-record delivery; implemented in the preview |
| Observer | Standing human inspection | Opt-in group bindings for selected health, metrics, and metadata; effective human access still needs qualification |
| Diagnostics | Temporary human operations and troubleshooting | Permission definitions available; named activation for changes, logs, configuration, and sessions remains planned |

Deployment trusts one designated Braintrust source identity through Microsoft
Entra workload identity federation. It uses Azure access tokens without storing
a customer client secret. Engineers will use individual customer-tenant Entra
identities rather than Deployment credentials. See the [identity guide](identity.md).

```mermaid
flowchart TD
    B[Braintrust deployment automation] -->|federated authentication| E[Customer Entra token service]
    E --> D[Deployment identity]
    subgraph CUSTOMER["Customer Azure subscription"]
        P[Protected bootstrap group]
        W1[Enrolled workload group: data plane A]
        W2[Enrolled workload group: data plane B]
        S[(Per-plane deployment state)]
        L[(Operation records)]
        P --- D
        P --- S
        P --- L
    end
    D -->|provision and operate| W1
    D -->|provision and operate| W2
    D -->|read and write| S
    D -->|write records| L
```

### Effective access

This table describes the Deployment package when enabled and the capabilities
of the opt-in human definitions. Bootstrap can install standing Observer grants;
it creates no Diagnostics assignments. Human authorization remains unqualified.
See the [human capability and scope map](permissions.md#human-profiles).

| Capability | Deployment | Observer | Diagnostics, activation planned |
| --- | --- | --- | --- |
| Infrastructure health and metadata | Yes, within enrolled scopes | Approved inspection | Approved inspection |
| Infrastructure and application changes | Privileged lifecycle management | No | Defined operational changes |
| Deployment state | Read/write/delete in designated workload state containers | No | No direct grant |
| Workload secrets, keys, and Blob data | Broad access within enrolled workload groups | No | Through approved operational paths |
| AKS application administration | Cluster administration for Terraform/Helm operations | Node/namespace metadata and metrics only | Configuration, workload changes, and sessions in approved namespaces |
| Runtime identities, federation, roles, and grants | Dynamic management within enrolled groups; see IAM limits below | No | No intended IAM administration |
| Protected bootstrap identity, trust, and storage configuration | No management grant | No intended management grant | No intended management grant |
| New workload-group enrollment or subscription administration | Customer bootstrap operation | No | No |

Deployment deliberately has access to sensitive workload configuration and data.
It can also change workloads that use application credentials. Removing a
particular direct data grant would not establish that the operator cannot reach
data through those workloads. The [Deployment guide](deployment.md) identifies
the granted role families and storage scopes.

## Resource groups and regions

Each data plane has a primary enrolled workload resource group. AKS also creates
a service-managed [node resource group](https://learn.microsoft.com/en-us/azure/aks/faq#why-are-two-resource-groups-created-with-aks) for its infrastructure. The protected
bootstrap group is separate and must never be enrolled as a workload group.

Deployment administers every enrolled group under its regional bootstrap.
Separate groups, state containers, or resource names do not isolate data planes
from that shared identity. Access to unrelated groups, shared networks, or other
subscriptions requires a separately reviewed exception. Using explicit groups
permits a design for shared subscriptions; that configuration still requires
qualification of existing inherited grants and dependencies.

Observer group assignments in each regional bootstrap cover all matching
resources and current/future AKS clusters inside its enrolled groups. Reuse the
approved Observer groups across regions. Diagnostics definitions are also
regional; their temporary assignments remain future activation work. Neither
profile needs subscription-wide assignment merely to cover multiple regions.

## Customer controls and responsibilities

| Braintrust | Customer |
| --- | --- |
| Supplies the bootstrap and operates reviewed infrastructure and application releases | Applies and maintains the regional bootstrap and approved group enrollment |
| Uses the registered Deployment identity and records deployment operations | Owns deployment storage, independent recovery access, and retention decisions |
| Identifies changes that need broader permissions | Reviews and applies bootstrap permission changes |
| Defines support procedures and the planned human access profiles | Authorizes directory integration and configures applicable customer access and audit policies |

The bootstrap provisions per-plane state and operation-record containers in a
regional storage account. Its own Terraform state must remain in a separate,
durable customer-managed remote backend outside Deployment's administration and
access. Customers choose and provision that backend and retain the state for
future bootstrap updates; local state is not a supported customer setup. See
the [bootstrap state requirements](../modules/byoc-bootstrap/README.md#bootstrap-state).
Workload state can contain credentials and encryption material and must be
treated as sensitive.

The current storage profile uses Entra authorization and a public HTTPS endpoint
with shared-key access disabled. Private connectivity requires its own reviewed
network and DNS configuration. Customer-owned audit collection should cover
Azure control-plane activity and the required service and AKS logs. Operation
records complement those logs; they are not complete command/output transcripts.

## IAM delegation and permission changes

Deployment manages runtime identities, federation, custom roles, and assignments
as workloads change. Customers do not maintain an expected inventory of runtime
role IDs or apply a separate runtime IAM package for each release.

Azure's native assignment conditions can restrict recipients and known role
IDs. They cannot generally reject an assigned role by inspecting its permission
contents. An existing privileged custom role available at an enrolled group can
therefore provide additional IAM administration inside that group. **The MVP
accepts this workload authority.** The blocked-role list is an additional
safeguard, not a general permissions ceiling. See the [workload IAM limits](dynamic-runtime-iam.md#workload-iam-limits)
and [Microsoft's documented limitation](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles).

Protected bootstrap administration, unapproved resource groups, subscription
administration, and directory administration are outside the delegated scope.
Additional inherited or external grants can change effective access and must
be reviewed. Updating the data-plane module does not automatically update these
bootstrap permissions.

## Temporary Diagnostics

The planned Diagnostics workflow activates access for named engineers, with a
maximum requested duration of two hours. Braintrust-managed activation is the
default design. Customer-approved activation is a proposed option that still
requires proof that equivalent workload grants cannot bypass its approval gate.
It is not an available independent security guarantee in this preview.

Operational access can expose or modify customer data. Assignment expiry or
removal does not guarantee immediate token revocation or termination of an
existing connection. See the [Diagnostics guide](diagnostics.md) for the planned
lifecycle and its limits.

## Data retention and important limits

Data-plane retirement and bootstrap retirement are separate operations. Agree
on retained application data, backups, state history, and operation records
before deprovisioning. Do not remove a resource-group enrollment as a substitute
for retiring its data plane. Customers retain independent recovery and final
retirement authority.

Understand these boundaries:

- **Privileged deployment:** automation can access data and acquire additional
  IAM authority inside enrolled workload groups.
- **Shared access:** data planes under one bootstrap share Deployment authority;
  separate names and state files do not create separate operator identities.
- **Retention is not immutability:** Deployment can modify its workload state,
  and operation-record write access permits overwriting. Versioning and soft
  deletion aid recovery but do not prevent every destructive change.
- **Revocation takes coordination:** customer cutoff must address new token
  issuance, effective grants, issued credentials, active sessions, and the
  authority to recreate access.
- **Preview scope:** shared-subscription operation, the final infrastructure
  baseline, production execution, human profiles, and full credential-lifetime
  behavior need further qualification before customer rollout.

## Preview change history

| Date | Change | What to review |
| --- | --- | --- |
| 2026-12-11 | Established the regional bootstrap and Deployment access model. | Customer-enrolled groups, separate bootstrap state, dynamic runtime IAM, and accepted workload IAM authority under native Azure controls. |
| 2026-12-11 | Aligned the customer guides with the AWS managed BYOC documentation. | Ownership, onboarding, effective access, customer controls, and material limits; detailed engineering records are maintained separately. |
| 2026-12-11 | Published reviewable bootstrap permission files consumed directly by Terraform. | Custom permission JSON, the native Policy rule, assignment-condition template, and the complete role/scope map, including Microsoft built-in definitions. |
| 2026-12-11 | Validated fresh regional bootstrap creation with the bundled permission files. | Multiple workload groups were created/enrolled and the bootstrap converged without follow-up changes. Final customer rollout qualification remains separate. |
| 2026-12-11 | Added first-pass Observer and Diagnostics permission definitions for review. | Profile composition, exact JSON, intended resource/cluster/namespace scopes, operational authority, and gaps; no human roles are installed or role-tested. |
| 2026-12-11 | Wired the reviewed human permission files into an independent bootstrap opt-in. | Five definitions, optional standing Observer group bindings across enrolled groups, named-role delegation exclusions, and definition-only Diagnostics; live human qualification remains open. |
| 2026-12-11 | Exercised human-role creation and routine Observer access in a sandbox. | Allowed metadata/metrics and sampled denials; corrected collected-log definition to workspace table permissions, provider-registration prerequisites, and group-wide AKS authentication requirements. Named human activation remains unqualified. |
