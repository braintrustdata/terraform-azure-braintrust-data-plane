# Routine Observer live qualification

[Maintainer records](README.md) · [Human permissions](../permissions.md#human-profiles)

**December 11, 2026:** all 34 final routine API/capability checks passed in BYOC
Sandbox after the log-role correction and ResourceHealth prerequisite below.
All five role definitions were created and independently read back against the
canonical JSON. All test resources and active directory fixtures were removed,
independent readbacks verified absence, and the original inactive ResourceHealth
registration state was restored. The existing AKS cluster was preserved.

## Caller, installation, and scope

The test used source `9984c20` plus the two-file log-role correction recorded
below. A disposable Entra application/service principal belonged to a newly
created security group. The bootstrap's two Observer components were assigned
to that group at two workload scopes: an isolated fixture group and the existing
`loopaztest` sandbox group. The principal had zero direct Azure role assignments.
Its issued tokens contained the test-group claim, and Graph readback of the
exact membership relationship succeeded.

The application's test credential requested a two-hour lifetime. Sampled ARM,
Storage and AKS tokens each reported approximately one hour. This is fixture
authentication, not qualification of named human sign-in or a two-hour effective
access/session cutoff. No workforce federation or AWS configuration changed.

Installation targeted the actual module's human role/binding resources and inert
fixtures in a separate state. It was not a full combined bootstrap apply. The
dependency closure also created an unassigned Deployment managed-identity
fixture; no Deployment grants, federation credentials, state/evidence account,
or runtime IAM package were installed. A reviewed plan restricted creation to
the recorded test objects. The existing-group fixture was staged before its
`create=false` enrollment lookup.

The existing `loopaztest-sandbox` AKS cluster supplied Entra integration, Azure
RBAC, disabled local accounts, and a reachable endpoint. It was not recreated
or reconfigured. Kubernetes denials used nonexistent object names; exec and
namespace writes were checked with SelfSubjectAccessReview, without opening a
session or changing workloads. Returned application data was not logged.

## Final results

| Check | Observed result |
| --- | --- |
| Fresh principal before Observer grants | AKS management read returned 403 |
| Five role definitions and four Observer group assignments | Creation succeeded after the log fix; role contents, assignable scopes, principal/type, role IDs and assignment scopes matched Terraform/JSON readback |
| Group-only delivery | Exact group membership and token claim verified; zero direct grants on the test principal |
| Approved groups, inventory, VNet, private DNS, storage-account and Blob-service metadata | 200 |
| Metric definitions, metric namespaces, platform metrics | 200 |
| Resource Health | 200 after administrator registration; initially both callers received the same 409 prerequisite error |
| AKS metadata, node pools, and user connection configuration | 200; user configuration contained no embedded token/private key |
| Kubernetes namespace/node metadata and node/pod CPU-memory metrics | 200 through inherited group assignments |
| Test bootstrap group and an unapproved retained bootstrap group | 403 |
| Harmless identical-tag write to the isolated group; storage-key listing; empty Blob-container data read | 403 |
| Kubernetes pod/controller specifications, ConfigMaps, Secrets, pod logs, and RBAC reads | 403 |
| Pod exec and namespace write | SelfSubjectAccessReview returned 201 with `allowed=false` |
| AKS administrator-credential retrieval | 403 |
| Targeted convergence | Terraform plan exit 0, no changes for the installed test slice |

The count is 34 distinct final checks, not 34 requests without retries. The
initial role-creation failure and health prerequisite failure remain in the
append-only evidence. No unexpected allow was observed in the sampled checks.
These results do not establish exhaustive API or transitive containment.
PostgreSQL, Key Vault, Front Door and other inspection operations outside the
listed requests were not live-exercised; they still need integrated coverage.

## Findings and source changes

### Invalid collected-log action

Azure returned 400 `InvalidActionOrNotAction` for
`Microsoft.Insights/logs/ContainerLogV2/read`. The earlier draft substituted a
table into Microsoft's documented resource-log template, but this specific
operation was not registered/accepted in the sandbox. The other four definitions
had already been created. The original failure log was preserved before retry.

The corrected definition uses registered workspace Actions:

- `Microsoft.OperationalInsights/workspaces/read`
- `Microsoft.OperationalInsights/workspaces/query/read`
- `Microsoft.OperationalInsights/workspaces/query/ContainerLogV2/read`

Azure accepted creation, and all permission arrays matched readback. The role
description, customer scope map, and regression assertion were updated. This is
a **workspace/table** definition, not a resource-scoped AKS log permission. An
eventual assignment includes every record in that workspace's ContainerLogV2
table. Only an explicitly approved dedicated workload log workspace is currently
proposed; shared-workspace filtering and effective log-query behavior remain
unqualified. No Diagnostics grant or log query was performed.

See [Microsoft's legacy table-access example](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-table-access#configure-table-level-access-legacy-method).

### ResourceHealth registration

Observer and the sandbox administrator both received 409 `AuthError` while
`Microsoft.ResourceHealth` was `NotRegistered`. Registration was performed as
administrator, without broadening Observer, and the same Observer health read
then returned 200. The original inactive registration state was recorded for
cleanup restoration. Insights/ResourceHealth registration is now explicit in
the customer prerequisites.

### Every cluster in an enrolled group must satisfy AKS prerequisites

Inventory also showed an older non-Entra cluster colocated in the borrowed
group. Its credentials were not requested, and no access path through it was
tested. The borrowed group's configuration is not approved for customer use by
this pass. Group inheritance requires Entra integration, Azure RBAC and disabled
local accounts for **every** current/future cluster in the enrolled group.
Microsoft documents that cluster-user credentials on non-Entra clusters have
the same effect as cluster-admin. Customer guidance now states this requirement
explicitly; bootstrap does not enforce future cluster settings.

See [Microsoft's kubeconfig access guidance](https://learn.microsoft.com/en-us/azure/aks/control-kubeconfig-access).

## Cleanup and remaining qualification

Independent readback verified all 16 recorded ARM objects absent and
the test Terraform state empty. The four group grants were explicitly removed
before Terraform cleanup; the remaining 12 objects were removed by the reviewed
destroy. The temporary credential, principal, application and group were removed,
and Graph confirmed the active directory objects absent. The credential file is
gone. Existing AKS resources/workloads were not modified by the test.

ResourceHealth registration was restored from its temporary registered state to
`Unregistered` (originally
`NotRegistered`). These are inactive
registration states. Provider registration was the only temporary subscription
configuration change; no AWS configuration or retained bootstrap was changed.
The local verifier needed an empty-state JSON guard after destruction; the
corrected helper then completed all independent readbacks.

Custom-role deletion converged slowly: diagnostics-kubernetes 13m23s, diagnostics-logs 9m8s, diagnostics-management 4m21s, observer-kubernetes 4m11s, observer-management 7m57s.
Independent GETs already returned 404 for all five while Terraform was still
finishing its delete operations. This records the timing, not a proven root cause.

The following remain separate:

- Named external engineer sign-in, directory/group lifecycle and conditional
  access; the service-principal fixture is not an end-to-end human flow.
- Diagnostics service recovery, exec, workload changes and log-query behavior;
  only its definitions were created.
- Activation, approval, PIM/licensing, two-hour request policy, token/session
  turnover and cutoff. No session-expiry guarantee follows from these checks.
- Deployment's direct exclusions for the new human role IDs and adversarial
  scope/transitive paths. No escalation or alternate-identity probes were run;
  stop for the requested Daybreak confirmation before that phase.
- Fresh clusters/future-region enrollment, a full combined bootstrap apply, the
  final integrated `v2` module/chart, inherited native Kubernetes grants, and
  customer rollout qualification.

Local validation passed for all three Terraform roots, 15 bootstrap mock cases,
two runtime-fixture mock cases and five executor unit tests after the source fix.
Protected evidence is ignored under `.local-validation/2026-12-11-observer-routine/`:
source hashes/snapshot, saved plans/state, creation failure/success logs,
append-only events, status-only checks, cleanup readbacks and resumable drivers.
Credentials and tokens must not be published; the temporary credential file was
removed during access revocation.
