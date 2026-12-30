# Temporary Diagnostics access

[Back to overview](README.md#start-here)

**Design preview.** The [regional example](../examples/byoc-bootstrap/README.md#directory-managed-support)
assigns predefined roles to a customer-owned group. Microsoft Entra Privileged
Identity Management (PIM) governs temporary **membership**. Named activation
and removal worked in isolation. End-to-end workload access remains under review.

Diagnostics provides named engineers with temporary operational and
troubleshooting access. Logs, sensitive configuration, and workload sessions can
expose or modify customer data, including without an interactive shell.

## Activation and closure

A Braintrust authorizer opens an incident, records the reason,
names the responders and sets a shared deadline. Each eligible engineer
requests **at most two hours**, limited to the remaining window. A new window
requires fresh authorization. Engineers use Microsoft Entra PIM to submit,
track, cancel or deactivate their own requests. Braintrust supplies incident
details and answers PIM checks without delegated scheduling permission.

```mermaid
sequenceDiagram
    participant E as Engineer
    participant O as Braintrust support
    participant P as Customer Entra PIM
    participant A as Customer approver
    E->>O: Select authorized incident
    O-->>E: Show tenant, group, ticket, scope and time limit
    E->>P: Request Member activation with ticket and justification
    Note over E,P: PIM checks eligibility and MFA
    P->>O: Check responder, group, incident and time
    O-->>P: Approved
    opt Customer approval required
        P->>A: Request a decision
        A-->>P: Approve
        P->>O: Recheck the same request before provisioning
        O-->>P: Still authorized
    end
    P->>P: Activate member
    P-->>E: Show activation status and expiry
    Note over E,P: Verify membership and actual end time
```

- **Before use**, confirm the decision, membership and end time. If a request
  appears pending or unconfirmed, check PIM before retrying. Each engineer
  starts an individual session with fresh credentials.
- **At closure**, block new activations and check pending approvals. Let PIM
  expire membership or request early deactivation. Involve a customer custodian
  if the engineer cannot complete it. Closing the incident alone leaves active
  membership in place.
- **For each responder**, verify removal and record the decision, approval
  reference, actual start and end, and unresolved sessions. Observer continues
  while its separate assignment remains valid.

## Authorization

| Mode | Decision required before membership |
| --- | --- |
| Braintrust-managed (`braintrust`) | Braintrust confirms the incident and named responder. PIM enforces the customer’s Member policy. |
| Additional customer approval (`customer`) | The same check, approval by a member of the designated customer group and a second incident check before PIM provisions membership. |

The customer controls the approver group. Keep its members separate from
responders and audit changes. A group ID alone cannot establish that a different
person controls each account.

The design rejects a request if a required check fails or is unavailable,
the incident closes or too little time remains. Rechecking after approval
addresses the case where an incident closes while a request is pending.
It cannot recall access already provisioned.

**Customer approval relies on Braintrust's response.** The preapproval check
returns `Approved` to preserve the native approval step.
[Microsoft also supports `AutoApproved`](https://learn.microsoft.com/en-us/entra/id-governance/privileged-identity-management/privileged-identity-management-custom-extensions),
which can skip that step. The proposed workflow never selects this outcome.
Customer group owners can also change membership directly, and Deployment can
create equivalent workload grants inside enrolled groups. Review the
[workload IAM limits](dynamic-runtime-iam.md#human-access-and-customer-governance)
before relying on approval as a control.

## Permissions and scope

Observer comes from a separate standing assignment. Activation adds the
[service, Kubernetes and log permissions](permissions.md#human-profiles)
for **every target bound to the group**, even across regions. A ticket cannot
narrow those grants to a single data plane.
These cover application configuration and events, pod exec, pod deletion,
Deployment/StatefulSet changes, PostgreSQL restart/parameter changes, and legacy
Redis force reboot. Workload writes allow creating/changing workloads, not just
restarting or scaling them. Legacy Redis force reboot can cause data loss.

There is no direct grant to Secrets, service keys, Blob content, deployment
state, bootstrap administration, or IAM writes. Exec and workload changes can
still expose or modify customer data and use workload identities. This is not
a data-blind profile or an independent guarantee against indirect IAM access.

The collected-log definition permits `ContainerLogV2` table queries in an
approved dedicated Log Analytics workspace inside enrolled scopes. It covers
all records in that table, potentially from multiple clusters and namespaces;
Kubernetes namespace restrictions do not filter those logs. Effective log access
and shared-workspace isolation remain unqualified. It includes no audit-table
grant or all-table wildcard. Pod-log command mapping for Diagnostics, other log
layouts, AKS node-pool changes, and Azure Managed Redis recovery also remain open.
See the [log permission scope and limits](permissions.md#permission-choices-and-limits).

## Expiry and licensing limits

A two-hour access request is not a guaranteed two-hour cutoff for every issued
token or active connection. Assignment expiry and removal can take time to affect
authorization. [Existing credentials and sessions](https://learn.microsoft.com/en-us/entra/identity/users/users-revoke-access)
can retain access. In isolated testing, a previously issued Azure token still
worked after membership expired while a fresh token was denied. Entra also
required five minutes of active membership before early removal. Approval and
provisioning delays can move the actual schedule beyond the intended window.

PIM scheduling depends on applicable Microsoft Entra licensing. Microsoft
states that active time-bound assignments become permanent if the PIM license
or trial expires. License monitoring and a tested recovery/removal path are
therefore required before offering this design. See
[PIM licensing and license-expiry behavior](https://learn.microsoft.com/en-us/entra/id-governance/licensing-fundamentals#what-happens-to-pim-when-a-license-expires)
and [guest licensing](https://learn.microsoft.com/en-us/entra/id-governance/microsoft-entra-id-governance-licensing-for-guest-users).

## Audit and customer revocation

PIM sends activation details to the Braintrust HTTPS endpoint, including
request, principal and group identifiers, timing, ticket and justification.
Keep secrets and customer data out of ticket fields and free text.
The proposed service verifies the signed caller, issuer and audience against
the registered customer before matching the Guest, group and incident. Both
checks must refer to the same PIM request in customer approval mode.

Correlate the Braintrust incident and PIM request with customer Entra sign-in
and audit records, Azure Activity Log, service logs and AKS audit events.
API logs do not capture a complete command transcript. Review session
recording requirements separately.

For emergency removal, use independent customer administration to stop new
requests, remove active membership and withdraw affected role assignments.
Check who can recreate access, including Deployment. Verify the result with
fresh credentials and separately check existing tokens and open sessions.
