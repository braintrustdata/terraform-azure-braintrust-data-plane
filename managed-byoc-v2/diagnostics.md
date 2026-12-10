# Temporary Diagnostics access

[Back to overview](README.md#start-here)

**Status: design preview · Work in progress.** PIM scheduling is the preferred
design to validate. Ordinary RBAC remains an alternative. Neither pattern is an
implemented access contract in this package.

Diagnostics permits approved operational changes and troubleshooting. It can
expose or modify application data through logs, configuration, or running
workloads, including interactive sessions.

## Common access lifecycle

- Braintrust verifies the named engineer's current support eligibility, the need
  for deeper troubleshooting, and the selected authorization and notification
  requirements.
- The grant connects that engineer's customer Entra identity, the predefined
  Diagnostics permission set, and the approved resource scope. The proposed
  maximum request duration is two hours. Any extension is a new explicit request
  subject to the same cap and authorization checks; participant changes are explicit.
- The permission definition stays fixed. Activation changes the assignment, not
  the role's permissions or the engineer's workforce membership.
- Braintrust records the authorizing actor, participant, reason, scope, approval
  reference where applicable, start, expiry, extensions, and closure result.
- Standing Observer remains assigned before, during, and after Diagnostics.

## Who authorizes activation

The authorization mode is separate from the mechanism that creates and expires
the grant:

| Mode | Proposed authorization |
| --- | --- |
| Braintrust-managed, default | Braintrust activates access as needed for deeper troubleshooting and follows the operating agreement's notification requirements. Per-incident customer approval is not required by default. |
| Customer approval required, optional | The named engineer requests activation of an eligible PIM assignment. Customer-designated approvers must approve before Diagnostics becomes active. |

The optional mode requires a customer-controlled approval boundary, including
restrictions on alternate grants and policy changes. That boundary remains to be
implemented and validated. It is not established by recording consent in
Braintrust's workflow.

## Preferred pattern: PIM scheduling

### Default: Braintrust-managed activation

Braintrust's support access service requests an active, time-limited Azure
resource-role assignment for the approved engineer. The engineer uses their
existing Entra sign-in; no separate PIM self-activation is required in this mode.

```mermaid
flowchart TB
    G[Support-group eligibility]
    B[Braintrust support access service]
    E[Named engineer]
    subgraph CUSTOMER[Customer Azure environment]
        P[Azure PIM scheduling]
        D[Named Diagnostics assignment]
        O[Standing Observer assignment]
        R[Approved resource scope]
        P -->|create and expire| D
        D -->|temporary operational access| R
        O -->|approved health and metadata| R
    end
    G -.->|eligibility check| B
    B -->|permitted participant, scope and deadline| P
    B -.->|early removal and reconciliation| P
    E -->|individual Entra session| D
    E -->|individual Entra session| O
```

With valid licensing and assignment policy, Azure enforces the accepted schedule
even if Braintrust's access service is unavailable. Braintrust still handles
notification, early removal, authorized extensions, and reconciliation of the
resulting grant state. License-expiry behavior needs separate safeguards, as
described [below](#licensing-and-expiry-dependencies).
This uses PIM for Azure resource roles, separate from directory-role or group
membership administration. PIM licensing and assignment policy must support the
selected pattern. See [time-bound Azure roles](https://learn.microsoft.com/en-us/azure/role-based-access-control/pim-integration)
and [the PIM API model](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/pim-apis).

Adoption requires proving that activation authority is limited to the intended
Diagnostics role and scopes, without general access administration. Azure RBAC
delegation, customer-owned Azure Policy, and PIM assignment-expiration settings
are being evaluated together. Ordinary role-assignment restrictions cannot be
assumed to protect scheduling requests identically. Their exact enforcement
remains an open security question. Microsoft documents
[Policy restrictions on scheduling](https://learn.microsoft.com/en-us/azure/role-based-access-control/pim-integration#how-to-limit-the-creation-of-eligible-or-time-bound-role-assignments),
but that does not establish this design's complete permission boundary.

### Optional: customer-approved activation

For customers requiring approval of each activation, the proposed flow uses PIM
eligibility and engineer-requested activation. Customer-designated approvers
approve or deny the request under customer-owned role settings. Braintrust
provides incident context and tracks the window. Standing Observer remains
available while a request is pending or denied.

```mermaid
flowchart TB
    B[Braintrust support access service]
    E[Eligible named engineer]
    subgraph CUSTOMER[Customer Azure environment]
        C[Customer-designated approver]
        P[PIM eligible-role activation]
        D[Named Diagnostics assignment]
        O[Standing Observer assignment]
        R[Approved resource scope]
        C -->|required approval| P
        P -->|approved time-limited grant| D
        D -->|temporary operational access| R
        O -->|approved health and metadata| R
    end
    B -.->|incident and window context| E
    E -->|request activation| P
    E -->|individual Entra session| D
    E -->|individual Entra session| O
```

PIM approval applies to activation of an eligible assignment. It must not be
assumed to gate the administrator-created active schedule used by the default
mode. The optional mode therefore requires different grant authority: Braintrust
identities must not be able to bypass approval through direct assignments,
approval-policy changes, or equivalent human-access grants. Pending, denied,
and expired requests must leave Diagnostics inactive. These controls require
live validation. See [PIM approval and assignment settings](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/pim-resource-roles-configure-role-settings).

The native Deployment proposal does not yet establish that effective workload
IAM authority cannot create equivalent direct human grants. This optional
approval mode remains unqualified until that bypass assessment passes; PIM
settings and protected support identities alone do not establish it. See the
[native authority assessment](dynamic-runtime-iam.md#remaining-workload-authority-to-assess).

The intended gate controls human Diagnostics. Deployment automation remains privileged
because it can change workloads that access data; see the
[deployment trust boundary](README.md#customer-controls-and-important-limits).

## Alternative: ordinary RBAC

For Braintrust-managed activation, Braintrust creates the named engineer's
Diagnostics assignment and removes it at the recorded deadline or on early
closure. The identity path, permissions, access evidence, and standing Observer
assignment remain the same.

Ordinary assignments have no native scheduled expiry. Durable timers, retries,
and overdue-grant monitoring therefore belong to Braintrust. Loss of the access
service or its authority can leave a grant active beyond its intended window.

An independent customer-approval gate is not established by this assignment path.
Offering that combination would require a separately validated customer-controlled
grant mechanism.

| Boundary | PIM scheduling | Ordinary RBAC |
| --- | --- | --- |
| Active participant | Named engineer | Named engineer |
| Deadline enforcement | Azure schedule, subject to licensing and policy | Braintrust removes the assignment |
| Early closure | Request removal and verify state | Delete assignment and verify state |
| Main validation question | Narrow scheduling authority and effective expiry | Narrow assignment authority and reliable removal |

Both designs require a current eligibility check. A direct grant does not
automatically disappear when an engineer leaves the support group; lifecycle
reconciliation must account for active windows. Azure-enforced restriction to a
changing support cohort remains a separate design question.

## Licensing and expiry dependencies

Standard PIM resource-role scheduling requires the applicable Microsoft Entra ID
P2 or Governance entitlement; advanced Governance features are not inherently
required for this scheduling pattern. Confirm coverage for the relevant guest
engineers and approvers, separately from workforce provisioning requirements.
See [PIM licensing](https://learn.microsoft.com/en-us/entra/id-governance/licensing-fundamentals#privileged-identity-management)
and [guest licensing](https://learn.microsoft.com/en-us/entra/id-governance/microsoft-entra-id-governance-licensing-for-guest-users).

Microsoft documents that active time-bound assignments become permanent if the
PIM license or trial expires. License health, overdue-grant detection, and a
tested removal/recovery path are therefore part of the proposed operating model.
PIM does not remove Braintrust's reconciliation responsibility. See
[license-expiry behavior](https://learn.microsoft.com/en-us/entra/id-governance/licensing-fundamentals#what-happens-to-pim-when-a-license-expires).

## Expiry, evidence, and customer revocation

Assignment removal or expiry can take time to affect authorization. Existing
credentials and established connections follow native service behavior. Routine
closure does not proactively invalidate tokens or terminate sessions; a two-hour
grant is not a guaranteed two-hour maximum shell duration.
See [Azure authorization propagation](https://learn.microsoft.com/en-us/azure/role-based-access-control/troubleshooting).

We strongly recommend customer-controlled audit collection and retention for
activations and subsequent privileged activity. Customer-visible assignments,
Azure Activity Log, configured service audit logs, and Braintrust operation
records provide complementary evidence. API audit logs are not complete
command/output transcripts. AKS audit coverage and any required session recording
must be validated before enabling interactive access.

Customers retain independent authority to remove grants and revoke Braintrust's
ability to recreate them. Emergency cutoff must account for active credentials,
connections, and authorization propagation, using a customer recovery path that
does not depend on Braintrust access.

## Review priorities

Validate named-engineer isolation, Observer exclusions, restricted activation
authority, expiry during service outages and license changes, early removal,
offboarding, audit coverage, and customer revocation. For the optional approval
mode, also prove that unapproved requests and alternate grant paths cannot
activate Diagnostics. PIM remains preferred, with ordinary RBAC available as an
alternative, subject to these checks establishing the intended boundaries.
