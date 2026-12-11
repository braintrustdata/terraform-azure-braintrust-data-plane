# Fresh bootstrap provisioning after permission extraction

[Maintainer records](README.md) · [Permission guide](../permissions.md)

**December 11, 2026:** the bootstrap at `9bc0463` successfully provisioned from
empty state in BYOC Sandbox, `eastus2`, with the native Deployment package enabled.
The first post-apply plan had no changes. Cleanup completed and all 47 test
resources returned 404 on independent readback; the test state is empty. The
retained bootstrap also returned a no-change plan.

## Tested configuration and results

| Check | Observed result |
| --- | --- |
| Source | Git archive of `9bc0463`; all 16 tracked module-file hashes matched before retirement changes |
| Workload groups | Two bootstrap-created groups and one separately created existing-group fixture enrolled by name |
| Fresh plan/apply | 46 creates, zero updates or deletions; apply completed successfully on its first execution in 4m07s |
| Custom permissions | Three custom role definitions created; Azure readback matched their bundled JSON permission bodies and planned assignable scopes |
| Grants | 27 scoped assignments created; principal, role, scope, and condition readbacks matched the planned values |
| Trust | Deployment identity and exact federation record created; configured issuer, subject, and audience matched |
| Native Policy | Definition and three enforced assignments created; deployed rule matched the bundled JSON |
| Storage | One account and six independent state/record containers; shared keys/public Blob access disabled, versioning and 30-day deletion retention verified |
| Convergence | First subsequent plan returned exit 0 with no changes |
| Cleanup | Destroy completed; all 46 bootstrap objects and the existing-group fixture returned 404; test state empty |
| Retained bootstrap | Independent read-only plan returned exit 0, no changes |

The first test-harness plan attempted to enroll a group that did not yet exist
and failed at its data lookup. The fixture was then created before bootstrap,
as required by `create=false`. No bootstrap resources were applied by that
failed plan, and no change to the shipped module was needed.

## Cleanup timing observation

Custom-role deletion completed after 9m32s for the assignment role, 11m08s for
the authoring role, and 12m21s for the record writer. Azure Activity Log marked
the assignment-role delete successful while a later GET still returned 200;
other role GETs returned 404 before Terraform completed deletion. The run waited
for Terraform completion and then verified every recorded resource as absent.
These observations show delayed cleanup convergence, not a new provisioning
failure or a proven provider root cause. No module code fix or apply retry was
needed.

## Retirement and scope

Provisioning used the exact committed module in a disposable source snapshot.
For test retirement only, the four `prevent_destroy` settings were disabled in
that snapshot. A reviewed destroy plan was restricted to the recorded test
resource IDs and separate local state. The checked-in retention protections and
retained bootstrap were not changed. The pre-existing-group fixture is removed
separately after its enrollment grants and Policy assignment are retired.

This proves fresh bootstrap provisioning/configuration for this version. It does
not rerun AWS-to-Entra token exchange or effective Deployment authorization.
The federation subject used a unique test-role ARN; this run created no AWS
role and made no outbound-federation configuration changes. No AKS cluster, data plane,
application, or human support profile was deployed.

The final `v2` infrastructure/chart integration, full credential-lifetime
qualification, production executor, and actual human access remain separate
work, as recorded in the [readiness assessment](readiness.md).

Protected run evidence is ignored under
`.local-validation/2026-12-11-bootstrap-provisioning/`: source snapshot and hashes,
root configuration, state, saved plans, logs, outputs, append-only events, the
run manifest, and a resumable driver. Do not publish raw state or saved plans.
