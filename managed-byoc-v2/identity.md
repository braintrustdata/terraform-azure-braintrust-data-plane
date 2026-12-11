# Identity and trust

[Back to overview](README.md#start-here)

Deployment uses a customer-owned managed identity and Microsoft Entra workload
identity federation. Bootstrap can separately create human role definitions and
bind already-provisioned customer-tenant Entra groups to Observer. Named workforce
integration and temporary Diagnostics activation remain planned.

## Deployment trust

Bootstrap creates a user-assigned managed identity in the protected bootstrap
group. Its federation trust accepts the exact designated Braintrust AWS source
role through the account-specific outbound issuer and Azure exchange audience.
Braintrust supplies those identifiers for customer review during onboarding.
The trust does not admit the entire Braintrust account or arbitrary engineers.

Entra exchanges the signed source assertion for Azure access tokens associated
with Deployment. Braintrust does not store a customer client secret. The source
assertion and resulting Azure token have separate lifetimes; a short assertion
does not impose the same lifetime on the Azure token.

```mermaid
sequenceDiagram
    participant B as Braintrust automation
    participant S as Approved source identity
    participant E as Customer Entra token service
    participant A as Azure and AKS resources
    B->>S: Obtain signed workload assertion
    B->>E: Exchange assertion for Deployment access
    E-->>B: Azure access token
    B->>A: Operate under assigned Deployment permissions
```

Authentication establishes the caller. Resource assignments determine access.
An operation identifier supports audit correlation but does not reduce the
identity's permissions. The [Deployment guide](deployment.md) describes the
assigned scopes and data access.

Federation does not provide a network connection. Private AKS and service
endpoints require their own reviewed connectivity and DNS path. See
[Microsoft's federation overview](https://learn.microsoft.com/en-us/entra/workload-id/workload-identity-federation).

## Named engineer access

The intended human model represents each eligible Braintrust engineer
individually in the customer tenant through an approved Entra integration.
Customer external-access and applicable sign-in policies govern that access.
Engineers use their own identities and do not receive Deployment credentials.

Observer provides opt-in standing access to selected health, metrics, and
metadata through existing customer-tenant groups. Diagnostics is planned as a
temporary assignment for a named engineer; bootstrap creates its definitions
without assigning them. Enabling Diagnostics for one engineer should not elevate
the entire support group.
Approved support scope should include the enrolled data planes across regions;
new regions and groups must be covered by their bootstrap configuration.

The [human definitions and assignment map](permissions.md#human-profiles) describe
the bootstrap opt-in. Effective-role qualification, the workforce lifecycle,
group provisioning, and applicable licensing remain under development. Directory
integration does not itself grant Azure resource or Kubernetes permissions. See the [Diagnostics guide](diagnostics.md) for the
planned operational lifecycle.

## Onboarding and authorization

| Component | Customer administration |
| --- | --- |
| Deployment bootstrap | Authorize the source identity, apply the regional Terraform bootstrap, and approve enrolled groups and storage |
| Directory integration, planned | Authorize named external identities and their lifecycle, external-access policy, and any required provisioning |
| Observer resource access, opt-in preview | Supply existing Entra group IDs; bootstrap assigns the two Observer components at enrolled workload groups |
| Diagnostics resource access, planned activation | Use the predefined roles for temporary named assignments at approved resource and AKS namespace scopes |

Subscription administration and directory administration are separate
authorities. Customers must provide the appropriate administrators for each
component. Azure management access and Kubernetes authorization also require
separate configuration; subscription Reader alone does not define the intended
Observer profile or Kubernetes access.

## Revocation and recovery

The customer can use independent administrative access to remove federation,
remove effective grants, and prevent Braintrust from recreating access. Trust
removal blocks new exchanges once effective; it does not immediately invalidate
already-issued Azure tokens. Role changes have propagation delays, and existing
connections follow the affected service's behavior.

A durable cutoff must consider runtime identities and other grants inside the
enrolled groups, not only the primary Deployment identity. Human offboarding
must reconcile active assignments and sessions as well as directory membership.
Stopping identity synchronization alone is not proof that all resource access
has ended.
