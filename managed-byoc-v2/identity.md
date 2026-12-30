# Identity and trust

[Back to overview](README.md#start-here)

Deployment uses a customer-owned managed identity and Microsoft Entra workload
identity federation. Engineers sign in individually as B2B Guests. The
[directory integration](directory-integration.md) separates engineer enrollment
and access activation from the Deployment identity.

## Deployment trust

Bootstrap creates a user-assigned managed identity in the protected bootstrap
group. Its federation trust accepts the exact designated Braintrust AWS source
role through the account-specific outbound issuer and Azure exchange audience.
Braintrust supplies those identifiers for customer review during onboarding.
The trust does not admit the entire Braintrust account or arbitrary engineers.

Separately, Deployment manages the workload identities and federation
relationships that applications use inside enrolled resource groups.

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
    B->>E: Exchange assertion
    E-->>B: Azure access token
    B->>A: Use Deployment permissions
```

Authentication establishes the caller. Resource assignments determine access.
An operation identifier supports audit correlation but does not reduce the
identity's permissions. The [Deployment guide](deployment.md) describes the
assigned scopes and data access.

Federation does not provide a network connection. Private AKS and service
endpoints require their own reviewed connectivity and DNS path. See
[Microsoft's federation overview](https://learn.microsoft.com/en-us/entra/workload-id/workload-identity-federation).

## Named engineer access

Braintrust uses workforce group membership to determine which engineers
qualify for each support profile. Engineers authenticate through Braintrust
Entra ID and redeem an invitation to the customer directory on first use.
Customer policies may require a separate MFA registration.

A temporary [Enroll assignment](directory-integration.md#enrollment-and-removal)
allows sign-in to the verification application only. Before granting Observer,
Braintrust links two sign-ins in one enrollment transaction. It verifies
the engineer’s home tenant and object ID against the workforce record and
the customer tenant and Guest object ID against the Enroll assignment.
An email address alone cannot establish this link. The customer controls
external access, sign-in policy and group ownership. Engineers do not receive
Deployment credentials.

The Observer access package delivers standing group membership. Enrolled
engineers need no incident, separate approval or activation to inspect
infrastructure. The package can still expire or be revoked. A separate
Diagnostics package makes an engineer eligible to request temporary membership
through PIM. Activating one person does not activate the rest of the support
team. Each group receives its [Azure permissions](permissions.md#human-profiles)
from separate regional assignments. Every active member receives the combined
scope of those assignments.

## Onboarding and authorization

| Component | Customer administration |
| --- | --- |
| Deployment bootstrap | Authorize the source identity, apply the regional Terraform bootstrap, and approve enrolled groups and storage |
| [Directory integration](directory-integration.md) | Authorize named external identities and their lifecycle, external-access policy, and any required provisioning |
| Standing Observer access | Grant Azure inspection in enrolled groups and select individual AKS clusters for Kubernetes access |
| Diagnostics resource access | Bind the PIM group to approved resources and AKS namespaces in each region |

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
See [enrollment and removal](directory-integration.md#enrollment-and-removal)
for the separate package, eligibility and Guest lifecycle checks.
