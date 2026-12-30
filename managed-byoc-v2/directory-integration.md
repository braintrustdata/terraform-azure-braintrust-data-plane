# Customer directory integration

[Access model](README.md) · [Directory example](../examples/byoc-directory-integration/README.md) · [Regional permissions](permissions.md#human-profiles)

**Design preview.** The customer identity team configures support access once
per participating Microsoft Entra directory. Each subscription administrator
chooses which resources the support groups can reach. Braintrust manages
engineer enrollment and hosts the incident checks that Entra calls during
Diagnostics activation. Customers do not need to host a service.

## Trust and scope

```mermaid
flowchart TB
    subgraph BT["Braintrust"]
        Workforce["Workforce identity"] -->|Group membership| Support["Support access service"]
        Workforce -->|Engineer sign-in| Home["Braintrust Entra ID"]
    end
    subgraph Customer["Customer Entra ID"]
        Guest["B2B Guest"]
        Catalog["Dedicated access package catalog"]
        Observer["Observer group"]
        PIM["PIM for Groups"]
        Diagnostics["Diagnostics group"]
        Catalog -->|Standing membership| Observer
        Catalog -->|Eligibility| PIM
        Guest -->|Request with MFA| PIM
        PIM -->|Temporary membership| Diagnostics
    end
    Home -->|Authenticate| Guest
    Support -->|Manage assignments| Catalog
    Support <-.->|Incident check| PIM
    subgraph Azure["Customer Azure subscriptions"]
        Groups["Enrolled resource groups"]
        Clusters["Selected AKS clusters"]
        Targets["Selected resources and AKS namespaces"]
    end
    Observer -->|Azure inspection| Groups
    Observer -->|Kubernetes inspection| Clusters
    Diagnostics -->|Targeted roles| Targets
```

Each engineer signs in with their own identity. Customer policies govern Guest
access, multifactor authentication (MFA) and Conditional Access. The design
requires neither cross-tenant synchronization nor automatic invitation redemption.

**One activation covers every target assigned to the Diagnostics group** across
all participating regions and subscriptions. An incident ticket identifies the
reason for access. The regional role assignments determine the scope granted by this group.
Review the combined scope before sharing a group across environments.

## Customer setup

1. **Identity team.** Review the [installer privileges and inputs](../examples/byoc-directory-integration/README.md).
   Choose group owners, notification recipients and an [approval mode](diagnostics.md#authorization).
   Verify the Braintrust tenant, application IDs and callback hostname.
2. **Directory administrator.** Follow the [three Terraform phases](../modules/byoc-directory-integration/README.md#installation-sequence)
   in one dedicated state. Link the incident checks in the Entra portal between
   registration and integration. Review delegated consent separately. Terraform
   uses Microsoft Graph beta to verify the links, a production readiness limit.
3. **Subscription administrator.** Pass the full `regional_support` output to
   [each regional bootstrap](../examples/byoc-bootstrap/README.md#directory-managed-support).
   The regional bootstrap uses the three service principal object IDs to
   exclude those applications from Deployment's direct role assignment changes.
   Observer management inspection covers matching resources in enrolled
   groups. After deployment, [select individual clusters for Kubernetes
   inspection and separate Diagnostics targets](../examples/byoc-bootstrap/README.md#grant-access-after-deployment).

## Directory permissions

| Principal | Customer delegation | What to review |
| --- | --- | --- |
| Customer installer | Creates groups, enterprise applications, packages, policies and PIM extensions, then delegates catalog access | Broad installation privileges. Remove temporary rights after maintenance. |
| Braintrust assignment application | [Access package assignment manager](https://learn.microsoft.com/en-us/entra/id-governance/entitlement-management-delegate) on the dedicated catalog | Can assign **every package in that catalog**. Cannot edit package definitions. Keep unrelated packages out. No directory-wide entitlement write grant or PIM administration. |
| Braintrust interactive application | Observer group sign-in and separately reviewed delegated [PIM scheduling permission](https://learn.microsoft.com/en-us/graph/api/privilegedaccessgroup-post-assignmentschedulerequests?view=graph-rest-1.0) | Acts with the signed-in engineer's authority. `PrivilegedAssignmentSchedule.ReadWrite.AzureADGroup` is broader than self-activation. |
| Customer callback application | Identifies the audience for authenticated PIM requests to Braintrust | No Graph write grant. Review the destination and incident information sent to Braintrust. |
| Customer custodians | Own local groups and enterprise applications | Owners can change membership directly. Restrict and audit ownership. |

[Terraform delegation](../modules/byoc-directory-integration/delegation.tf)
creates the two local Braintrust enterprise applications. It grants no OAuth
consent, directory role to Deployment or application-level PIM write permission.

## Enrollment and removal

An access package grants a named Guest a defined entitlement. The customer
creates a connected organization in `proposed` status and two hidden packages
in a dedicated, externally visible catalog.

| Package | What enrollment delivers | When the engineer can use it |
| --- | --- | --- |
| Observer | Standing membership in the Observer group | While enrolled, without per-use approval or activation |
| Diagnostics | Eligibility for the Diagnostics group | Only after individual PIM activation |

The [package policies](../modules/byoc-directory-integration/catalog.tf)
target the Braintrust organization and disable self-service and on-behalf
requests. Braintrust checks workforce eligibility and requires Observer
before assigning Diagnostics. Entra does not enforce that sequence between
the packages.

```mermaid
sequenceDiagram
    participant W as Workforce directory
    participant O as Braintrust support
    participant E as Customer Entra
    W->>O: Engineer qualifies for Observer
    O->>E: Match the engineer to a customer Guest
    Note over O,E: New Guests redeem an invitation before verification
    O->>E: Request Observer package for the verified Guest
    Note over O,E: Verify delivery and Observer membership
    opt Engineer also qualifies for Diagnostics
        O->>E: Request Diagnostics package for the verified Guest
        E-->>O: Package status
        Note over O,E: Verify PIM eligibility and expiry
    end
    W->>O: Engineer leaves the support team
    Note over O,E: Stop new activations and renewals
    O->>E: Close access and remove Diagnostics package
    O->>E: Remove Observer package
    Note over O,E: Verify both removals and check existing sessions
```

- **Enrollment.** Verify the [identity mapping](identity.md#named-engineer-access)
  before granting access. Delivery can take minutes. An assignment receipt
  alone cannot confirm effective access.
- **Renewal.** Both packages default to 90 days. The assignment manager can
  specify different schedules. The default is not a hard maximum.
  [PIM eligibility expires separately](https://learn.microsoft.com/en-us/entra/id-governance/entitlement-management-access-package-pim-reference).
  In isolated testing both packages renewed, but the Diagnostics eligibility
  end date stayed fixed. An engineer could lose the ability to activate while
  their package still appears assigned.
- **Removal.** Check pending requests, active memberships and sessions. Before
  removing a final package, review [Guest lifecycle settings](https://learn.microsoft.com/en-us/entra/id-governance/entitlement-management-external-users).
  Entra can block or delete a governed Guest who may have unrelated access.
- **Emergency suspension.** Withdraw catalog delegation to prevent new
  assignments. Existing assignments require separate removal. Remove regional grants where needed and
  follow the [closure procedure](diagnostics.md#audit-and-customer-revocation).

## Customer prerequisites

[Eligible package assignments](https://learn.microsoft.com/en-us/entra/id-governance/entitlement-management-access-package-eligible)
and [PIM extensions](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/privileged-identity-management-custom-extensions)
require Microsoft Entra ID Governance or Entra Suite. P2 alone is insufficient.
Review [licensing for administrators and approvers](https://learn.microsoft.com/en-us/entra/id-governance/licensing-fundamentals),
[group-based application assignment](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/assign-user-or-group-access-portal),
[guest billing and subscription linkage](https://learn.microsoft.com/en-us/entra/id-governance/microsoft-entra-id-governance-licensing-for-guest-users),
external collaboration and audit retention. The integration leaves billing and
tenant-wide sign-in policy under customer control.

**Validation scope.** The catalog application added and removed both packages
for an existing Guest. The catalog role did not provide direct membership
reads. Administrators independently checked group membership and PIM
eligibility. Automated first-time enrollment, verification, renewal and
offboarding without customer help remain under review.
