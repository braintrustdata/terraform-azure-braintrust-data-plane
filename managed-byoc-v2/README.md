# Azure managed BYOC access model

Braintrust operates the data plane. The customer owns the Entra directory,
Azure subscriptions, regional bootstraps, deployment state and audit destinations.
Customers choose which workload groups Braintrust may administer and which
resources support engineers may troubleshoot.

**Design preview.** Review the [human access architecture](directory-integration.md#trust-and-scope),
[activation sequence](diagnostics.md#activation-and-closure) and
[permission map](permissions.md#human-profiles) alongside Deployment.
Engineers request temporary access directly in Microsoft Entra Privileged
Identity Management (PIM). The [directory Terraform example](../examples/byoc-directory-integration/README.md)
covers Enroll, Observer and Diagnostics. Customers can review and provision
Deployment independently. The support workflow still requires Braintrust
applications and live incident checks. Production integration remains under review.

**Prerequisites.** Use a dedicated Azure subscription for managed BYOC.
Managed support requires Microsoft Entra ID Governance or Entra Suite and
applicable guest governance billing. See [directory prerequisites](directory-integration.md#customer-prerequisites).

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
| Customer directory setup, licensing and delegated authority | [Directory integration](directory-integration.md) |
| Temporary human operations | [Diagnostics guide](diagnostics.md) |
| Terraform configuration and customer handoffs | [Regional example](../examples/byoc-bootstrap/README.md) · [Directory example](../examples/byoc-directory-integration/README.md) |

## From review to deployment

For Deployment alone, follow the [regional installation steps](../examples/byoc-bootstrap/README.md#deployment-only).
Skip the directory and Diagnostics steps. You can protect existing service
principals without granting engineer access.

1. **Select the scope.** Choose the subscription, region and workload resource
   groups. Confirm service registrations, quotas and network access. Prepare
   customer-managed remote state outside Deployment's access, with separate
   keys for directory configuration and each regional bootstrap.
2. **Configure support access once per participating Entra directory.**
   The identity team reviews [directory permissions](directory-integration.md#directory-permissions),
   verifies sign-in-only enrollment and links the incident checks in Entra.
   After [registration, integration and delegation](../modules/byoc-directory-integration/README.md#installation-sequence),
   the team passes `regional_support` to each subscription administrator.
   The regional administrator verifies the support group and application
   identities before granting access.
3. **Bootstrap before deployment.** The subscription administrator applies the
   [regional bootstrap](../modules/byoc-bootstrap/README.md) to create the
   protected identity, federation trust, storage and scoped grants, and create
   or enroll the workload groups. One bootstrap supports multiple data planes
   in a subscription and region. Each additional region needs its own bootstrap.
4. **Register and deploy.** Share the reviewed `deployment_identity` and
   `workloads` outputs with Braintrust. Keep bootstrap state and installer credentials private.
   Braintrust uses Deployment to apply the agreed Terraform and Helm releases.
5. **Select support targets after deployment.** The customer reapplies the
   [regional bootstrap](../examples/byoc-bootstrap/README.md#grant-access-after-deployment)
   for Observer access to specific AKS clusters and Diagnostics access to
   selected resources and application namespaces. Until then, a configured
   Observer group has Azure inspection only and Diagnostics has no grants here.

Braintrust manages routine infrastructure and application releases. Customers
update the regional bootstrap to enroll new data planes, change support
targets or adopt new bootstrap permissions.

## Roles and access

| Profile | Purpose | Access and availability |
| --- | --- | --- |
| Deployment | Automated infrastructure and application lifecycle | Standing workload administration, access to service data and deployment state, and permission to write operation records |
| Observer | Standing read access for enrolled engineers | Inspect selected health, metrics and infrastructure metadata without per-use approval or PIM activation |
| Diagnostics | Temporary troubleshooting and recovery | Each engineer requests PIM activation for up to two hours. Customers can require an additional approval. |

Deployment trusts one designated Braintrust source identity through Microsoft
Entra workload identity federation. It uses Azure access tokens without storing
a customer client secret. Engineers sign in as named Guests in the customer directory. See the [identity guide](identity.md).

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

**Observer is the standing baseline for managed support.** Engineers can use it
while enrolled, subject to customer sign-in policies. It grants no direct read
access to application logs, stored workload data or secrets. Resource names,
tags and metric dimensions can contain customer-supplied text.

**Kubernetes access requires a separate customer decision for each cluster.**
The bootstrap [checks AKS authentication](permissions.md#permission-choices-and-limits)
before granting cluster-user access. On a cluster without Entra integration,
the same credentials can confer administrator access.

**Diagnostics adds temporary permissions** to that baseline. The customer
assigns roles to the Diagnostics group at selected targets. One activation
covers every target assigned to that group, even across regions.
See the [capability and scope map](permissions.md#human-profiles).

| Capability | Deployment | Observer | Diagnostics during activation |
| --- | --- | --- | --- |
| Infrastructure health and metadata | Yes, within enrolled scopes | Standing read access | Same as Observer |
| Infrastructure and application changes | Privileged lifecycle management | No | Defined operational changes |
| Deployment state | Read/write/delete in designated workload state containers | No | No direct grant |
| Workload secrets, keys, and Blob data | Broad access within enrolled workload groups | No | No direct grant. Workload sessions and changes can expose data |
| AKS application administration | Cluster administration for Terraform/Helm operations | Node/namespace metadata and metrics on selected clusters | Configuration, workload changes, and sessions in approved namespaces |
| Runtime identities, federation, roles, and grants | Dynamic management within enrolled groups; see IAM limits below | No | No direct grant. Workload identities can provide indirect access |
| Protected bootstrap identity, trust, and storage configuration | No management grant | No intended management grant | No intended management grant |
| New workload-group enrollment or subscription administration | Customer bootstrap operation | No | No |

Deployment deliberately has access to sensitive workload configuration and data.
It can also change workloads that use application credentials. Removing a
particular direct data grant would not establish that the operator cannot reach
data through those workloads. The [Deployment guide](deployment.md) identifies
the granted role families and storage scopes.

## Resource groups and regions

Each data plane has a primary enrolled workload resource group. AKS also creates
a service-managed [node resource group](https://learn.microsoft.com/en-us/azure/aks/faq#why-are-two-resource-groups-created-with-aks-) for its infrastructure. The protected
bootstrap group is separate and must never be enrolled as a workload group.

One dedicated subscription can host multiple Braintrust data planes across
regions. Each regional Deployment identity administers all enrolled groups
and can access each plane's state within that bootstrap. Shared subscriptions
are exceptions that require a separate customer security review of existing
resources, inherited access and dependencies.

Reuse the directory's support groups in each region. Observer management
inspection covers matching resources as they appear in enrolled groups.
New AKS clusters require explicit selection for Kubernetes access. Diagnostics
covers only the targets bound to its group.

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

**Treat Deployment as a privileged administrator within enrolled groups.**
Azure RBAC conditions restrict direct assignments and Azure Policy limits
runtime role definitions. Deployment can still gain additional IAM authority
within those groups through the identities and permissions it manages.
See the [workload IAM limits](dynamic-runtime-iam.md#workload-iam-limits)
and [Microsoft's documented limitation](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles).

Protected bootstrap administration, unapproved resource groups, subscription
administration, and directory administration are outside the delegated scope.
Additional inherited or external grants can change effective access and must
be reviewed. Updating the data-plane module does not automatically update these
bootstrap permissions.

## Temporary Diagnostics

Each named engineer requests up to two hours. Braintrust-managed activation
checks an authorized incident. The optional customer approval path adds a
decision in Entra and a second incident check before access starts. This
control depends on the Braintrust callback and applies to the PIM workflow.
It cannot prevent equivalent grants through workload administration.

Operational access can expose or modify customer data. Assignment expiry or
removal does not guarantee immediate token revocation or termination of an
existing connection. See the [Diagnostics guide](diagnostics.md) for the planned
lifecycle and its limits.

## Security boundaries and recovery

| Area | What to review |
| --- | --- |
| Subscription | Use a dedicated subscription. All data planes under one regional bootstrap share a Deployment identity. |
| Deployment | Can access workload data and gain additional IAM authority through workload identities in enrolled groups. |
| Bootstrap | The customer controls trust, enrollment and bootstrap state. Deployment has separate access to workload state and operation records. |
| Observer | Standing access to selected metadata and metrics. No per-use approval or direct workload data grant. |
| Diagnostics | Named activation for up to two hours with optional customer approval. Issued credentials and active sessions can outlive membership. |
| Audit and recovery | Keep independent customer logs and recovery access. Deployment can modify workload state and overwrite operation records. |

When [revoking access](identity.md#revocation-and-recovery), review issued credentials,
active sessions and identities that can restore access. Agree on retention of
application data, backups, state history and operation records. Retire the
data plane before removing its enrollment or retiring the bootstrap.

**Preview scope.** The final infrastructure release, production execution,
end-to-end support access and credential lifetimes still require qualification.

## Preview change history

| Date | Change | What to review |
| --- | --- | --- |
| 2026-11-06 | Published the initial Azure architecture preview. | Proposed federated Deployment, standing Observer, named Diagnostics, and temporary-access options. |
| 2026-12-03 | Clarified the proposed human-access lifecycle and onboarding. | Braintrust-managed activation, optional customer-approved PIM activation, and licensing/revocation considerations. |
| 2026-12-11 | Introduced the regional bootstrap and Deployment access model. | Customer-enrolled groups, durable remote bootstrap state, and accepted workload IAM authority under native Azure controls. |
| 2026-12-11 | Published reviewable bootstrap permissions consumed directly by Terraform. | Custom permission JSON, the native Policy rule, assignment conditions, and the complete role/scope map, including Microsoft built-in definitions. |
| 2026-12-11 | Added a Terraform option to install human role definitions and standing Observer assignments. | Human capabilities and scopes, AKS prerequisites, log-workspace limits, and the remaining human-access and activation qualification. |
| 2026-12-18 | Added the [Entra support access design](directory-integration.md), diagrams and Terraform examples. | Guest sign-in and enrollment, standing Observer access, [Diagnostics activation and removal](diagnostics.md), optional customer approval and regional targets. |
| 2026-12-18 | Made the full [Deployment permission set](permissions.md#deployment-assignment-map) standard in the regional bootstrap. | Standing workload permissions, indirect IAM authority and restrictions on direct role assignments to the directory integration service principals. |
| 2026-12-30 | Updated the [regional bootstrap](../examples/byoc-bootstrap/README.md#deployment-only) for Deployment without human access. | Verify the tenant, dedicated federation trust, separate administrator backend and protected service principal IDs. Share only the two Deployment registration outputs. |
| 2026-12-30 | Restricted Observer Kubernetes grants to explicitly selected AKS clusters. | Review the [cluster checks](permissions.md#permission-choices-and-limits) and [remove earlier group-wide Kubernetes grants](../examples/byoc-bootstrap/README.md#upgrade-an-earlier-observer-installation) before selecting clusters. |
| 2026-12-30 | Clarified [first-use verification](directory-integration.md#enrollment-and-removal) and [native PIM activation](diagnostics.md#activation-and-closure). | Review the three separate packages, sign-in permissions and customer approval. The directory example at that revision used the earlier two-package design. |
| 2026-12-30 | Updated the [directory Terraform](../modules/byoc-directory-integration/README.md) and [regional handoff](../examples/byoc-bootstrap/README.md#directory-managed-support) for Enroll, Observer and Diagnostics. | Review [installer permissions](../examples/byoc-directory-integration/README.md#installer-permissions), sign-in consent, PIM eligibility and [migration from earlier previews](../modules/byoc-directory-integration/README.md#existing-installations). |
