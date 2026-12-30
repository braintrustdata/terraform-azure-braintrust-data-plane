# Customer directory integration

[Access model](README.md) · [Enrollment](#enrollment-and-removal) · [Regional permissions](permissions.md#human-profiles)

**Design preview.** The customer identity team configures support access once
per participating Microsoft Entra directory. Each subscription administrator
chooses which resources the support groups can reach. Braintrust manages
engineer enrollment and hosts the incident checks that Entra calls during
Diagnostics activation. Customers do not need to host a service.

The [directory example](../examples/byoc-directory-integration/README.md)
uses one customer-owned Terraform state for all three installation phases.
It configures the access packages, groups and incident checks. It does not
enroll engineers or operate the Braintrust callback service. Deployment
works independently of support enrollment.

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
        Catalog -->|Temporary Enroll role| Enrollment["Sign-in verification"]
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

1. **Identity team.** Choose owners, notification recipients and an
   [approval mode](diagnostics.md#authorization). Verify the publisher tenant,
   application IDs and callback hostname. Review existing partner connections
   and enterprise applications with their owners before creating new ones.
2. **Directory administrator.** Review the [installer permissions](../examples/byoc-directory-integration/README.md#installer-permissions). Register the
   catalog, groups and incident checks in a dedicated customer-controlled
   state. Link the checks to the Diagnostics Member policy in Entra. Verify
   the effective policy, sign-in consent and all three package grants before
   delegating catalog assignment management. Automated link verification
   relies on [Microsoft Graph beta](https://learn.microsoft.com/en-us/graph/api/resources/unifiedrolemanagementpolicycustomextensionrule?view=graph-rest-beta),
   a production readiness limit.
3. **Subscription administrator.** Review the directory's `regional_support`
   output with the [regional inputs](../examples/byoc-bootstrap/README.md#directory-managed-support).
   Verify the tenant, both group IDs and
   the local object IDs of the assignment, enrollment and callback service
   principals. Keep the principals [protected from direct assignment changes](permissions.md#assignment-conditions)
   even when suspending human access.
   Observer management inspection covers matching resources in enrolled
   groups. After deployment, [select individual clusters for Kubernetes
   inspection and separate Diagnostics targets](../examples/byoc-bootstrap/README.md#grant-access-after-deployment).

## Directory permissions

| Principal | Customer delegation | What to review |
| --- | --- | --- |
| Customer installer | Creates groups, enterprise applications, packages, policies and PIM extensions, then delegates catalog access | Broad installation privileges. Remove temporary rights after maintenance. |
| Braintrust assignment application | [Access package assignment manager](https://learn.microsoft.com/en-us/entra/id-governance/entitlement-management-delegate) on the dedicated catalog | Can assign **every package in that catalog**. Cannot edit package definitions. Keep unrelated packages out. No directory-wide entitlement write grant or PIM administration. |
| Braintrust enrollment application | Temporary Enroll role and sign-in scopes `openid` and `profile` | Verifies the engineer’s identity. No delegated PIM scheduling or directory write permission. |
| Customer callback application | Identifies the audience for authenticated PIM requests to Braintrust | No Graph write grant. Review the destination and incident information sent to Braintrust. |
| Customer custodians | Own local groups and enterprise applications | Owners can change membership directly. Restrict and audit ownership. |

The engineer submits the request in Entra. Braintrust checks the incident
when PIM calls the registered endpoint. Deployment needs no directory role
for either operation.

## Enrollment and removal

The customer reviews the Braintrust partner relationship and keeps exactly
three packages in a dedicated catalog. Each package grants one entitlement.

| Package | What enrollment delivers | When the engineer can use it |
| --- | --- | --- |
| Enroll | Sign-in to the verification application only | During first-use verification, with no workload access |
| Observer | Standing membership in the Observer group | While enrolled, without per-use approval or activation |
| Diagnostics | Eligibility for the Diagnostics group | Only after individual PIM activation |

Braintrust checks workforce eligibility and verifies the home and Guest
accounts before requesting Observer. It requires current Observer coverage
for Diagnostics. The assignment service must enforce this sequence across
the three packages.

```mermaid
sequenceDiagram
    participant W as Workforce directory
    participant O as Braintrust support
    participant E as Customer Entra
    W->>O: Engineer qualifies for Observer
    O->>E: Request a short Enroll assignment
    Note over O,E: Confirm delivery and complete invitation redemption if needed
    Note over O,E: Verify linked home and Guest sign-ins
    O->>E: Request Observer for the verified Guest
    Note over O,E: Confirm Observer delivery
    O->>E: Remove Enroll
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
  before granting support access. Enroll defaults to one hour. A delivery
  receipt alone cannot establish the identity link or effective access.
- **Renewal.** Observer and Diagnostics default to 90 days. Both assignments
  expire. Extend Observer first and keep Diagnostics within its coverage.
  The Diagnostics group allows permanent eligibility so a separate eligibility
  timer does not cut short a renewed package. The package still expires and
  each activation is limited to two hours. Review any separate manual grants.
- **Removal.** Check pending requests, active memberships and sessions. Before
  removing a final package, review [Guest lifecycle settings](https://learn.microsoft.com/en-us/entra/id-governance/entitlement-management-external-users).
  Entra can block or delete a governed Guest who may have unrelated access.
  A blocked returning Guest requires customer review and fresh verification.
- **Emergency suspension.** Withdraw catalog delegation to prevent new
  assignments. Follow the [closure procedure](diagnostics.md#audit-and-customer-revocation)
  for active access and withdraw affected regional grants. Preserve the
  service principal exclusions when removing support bindings.

## Customer prerequisites

[Eligible package assignments](https://learn.microsoft.com/en-us/entra/id-governance/entitlement-management-access-package-eligible)
and [PIM extensions](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/privileged-identity-management-custom-extensions)
require Microsoft Entra ID Governance or Entra Suite. P2 alone is insufficient.
Review [licensing for administrators and approvers](https://learn.microsoft.com/en-us/entra/id-governance/licensing-fundamentals),
[group-based application assignment](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/assign-user-or-group-access-portal),
[guest billing and subscription linkage](https://learn.microsoft.com/en-us/entra/id-governance/microsoft-entra-id-governance-licensing-for-guest-users),
external collaboration and audit retention. The integration leaves billing and
tenant-wide sign-in policy under customer control.

**Validation scope.** An assisted installation in an existing directory
covered partner reuse, recovery of an interrupted Enroll association,
customer approval configuration and catalog delegation. Separate tests
covered linked sign-in, package delivery and individual PIM activation.
An independent fresh installation, unattended recovery and end-to-end
production operation remain under review.
