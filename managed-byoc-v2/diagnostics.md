# Temporary Diagnostics access

[Back to overview](README.md#start-here)

**Activation is planned:** the opt-in bootstrap can create the human role
definitions and optional standing Observer bindings. It creates no Diagnostics
assignments or activation/expiry workflow. The [permission files and scope map](permissions.md#human-profiles)
are wired into Terraform, but live human authorization remains unqualified.
This guide describes the intended Diagnostics lifecycle and its limits.

Diagnostics provides named engineers with temporary operational and
troubleshooting access. Logs, sensitive configuration, and workload sessions can
expose or modify customer data, including without an interactive shell.

## Activation and closure

1. Braintrust checks the engineer's current eligibility, the operational need,
   requested scope and duration, and applicable notification or approval rules.
2. Access is assigned to that engineer's customer-tenant identity using the
   predefined Diagnostics permissions. The maximum requested duration is two
   hours; an extension requires a new authorized request subject to the same cap.
3. The engineer connects using their individual Entra session. Standing Observer
   remains available before, during, and after the Diagnostics window.
4. Braintrust records the authorizing actor, participant, reason, scope, start,
   deadline, extensions, and closure result, including any approval reference.
5. Early closure or expiry removes the temporary grant and verifies the result.
   Failed removal must remain visible and recoverable.

The preferred expiry mechanism is Azure PIM resource-role scheduling. It requires
appropriate customer licensing, policy configuration, and a qualified removal
and recovery path. Ordinary RBAC with Braintrust-managed removal remains a
candidate where suitable; an ordinary assignment has no native deadline. The
activation mechanism is not a completed service in this preview.

## Authorization

| Mode | Intended behavior |
| --- | --- |
| Braintrust-managed, default design | Braintrust activates eligible named access for troubleshooting and follows the agreed customer notification requirements |
| Customer approval required, proposed option | A customer-controlled approval is required before activation; offering this mode depends on qualifying the approval gate and alternate access paths |

The optional approval mode is not an independent security guarantee today.
Deployment is privileged within enrolled groups, and equivalent workload grants
may bypass a restriction on the named Diagnostics role. Protected support
identities and PIM settings alone do not resolve that limit. See
[workload IAM authority](dynamic-runtime-iam.md#human-access-and-customer-governance).

## Permissions and scope

Diagnostics retains the Observer baseline and adds the [service, Kubernetes,
and log permissions](permissions.md#human-profiles).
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

The planned scope spans enrolled data planes across regions. It does not imply
access to unrelated customer groups, directory administration, or the protected
bootstrap. A grant to the whole subscription is not required merely to cover
multiple regional bootstraps.

## Expiry and licensing limits

A two-hour access request is not a guaranteed two-hour cutoff for every issued
token or active connection. Assignment expiry and removal can take time to affect
authorization. Existing credentials and sessions require separate measurement;
routine closure is not immediate session termination.

PIM scheduling depends on applicable Microsoft Entra licensing. Microsoft
states that active time-bound assignments become permanent if the PIM license
or trial expires. License monitoring and a tested recovery/removal path are
therefore required before offering this design. See
[PIM licensing and license-expiry behavior](https://learn.microsoft.com/en-us/entra/id-governance/licensing-fundamentals#what-happens-to-pim-when-a-license-expires)
and [guest licensing](https://learn.microsoft.com/en-us/entra/id-governance/microsoft-entra-id-governance-licensing-for-guest-users).

## Audit and customer revocation

Customer-owned Azure Activity Log, configured service and AKS audit logs, and
Braintrust operation records provide complementary evidence. API logs are not
complete command/output transcripts. Interactive access requires separately
qualified audit and any agreed session-recording controls.

Customers retain independent access to remove grants, prevent their recreation,
and recover from failed closure. Emergency cutoff must account for issued
credentials, active connections, propagation, and the effective Deployment
permissions, as well as the named Diagnostics assignment.
