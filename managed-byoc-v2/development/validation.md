# Deployment sandbox validation

[Back to overview](../README.md#start-here) · [Deployment contract](../deployment.md)

**December 9, 2026 checkpoint:** Chunks 3–6 passed, chunk 7 found an IAM
escalation path, and chunk 8 measured credential and recovery behavior. This is
one isolated IAM/state fixture using Terraform 1.17.2 and AzureRM 5.16.0 from
implementation checkpoint `08b1c74`. It does not qualify the full data-plane
module, protected-IAM enforcement, human support access, or a customer bootstrap.

These are historical test results, not a passing record for the replacement
native proposal. The controller experiment was discarded; see the source
cleanup entry below.

The experiment used the BYOC Development AWS account and BYOC Sandbox Azure
subscription. Bootstrap used the sandbox administrator; positive runtime/state
operations used the bootstrapped Deployment identity with CLI fallback disabled.
Bootstrap state stayed in a protected local file, separate from workload Blob
state. That local lab choice does not qualify a customer bootstrap backend.

## Results and limits

| Chunk | Result | Evidence scope and remaining coverage |
| --- | --- | --- |
| 1. Local validation | Passed again at this checkpoint | Formatting, schema checks and nine mocked plans rerun passed; the prior lint result is from the implementation checkpoint. These do not prove Azure authorization. |
| 2. AWS outbound token | Passed; temporary setup cleaned up | RS256 signature verified; incorrect audience, algorithm and excessive lifetime rejected by AWS policy. |
| 3. Azure preflight/bootstrap | Passed | Caller/subscription/tenant and provider registrations checked; saved creation plan reviewed; administrator created the isolated bootstrap, workload scope, state account and inert support sentinels. |
| 4. AWS → Entra authentication | Passed for the tested claims | Exact approved AWS role exchanged directly into Deployment; wrong source role and audience returned Entra 401 responses. A different issuer remains untested; assertion expiry, renewal and trust removal were tested in chunk 8. |
| 5. Terraform state | Passed for public-endpoint Entra access | OIDC init/write/read/no-change, native Blob lease collision/release, version metadata and another-container 403. Deployment also received 403 for state-account management read and key listing. Interrupted-run recovery passed in chunk 8; private networking and live bootstrap-backend isolation remain open. |
| 6. Runtime IAM lifecycle | Passed | Deployment created a managed identity, DNS metadata custom role and assignment; updated the description; refreshed; eventually obtained an empty plan without another apply; then removed all three. Administrator GETs confirmed absence. Runtime-identity sign-in and DNS metadata read passed in the second run. No AKS, DNS zone or application was created. |
| 7. Protected IAM/escalation | **Failed acceptance** | Direct changes to protected identities, trust, definitions and grants returned authorization denials. The transitive test succeeded: Deployment edited an allowlisted runtime role at its workload-scoped endpoint; the runtime identity then granted an unapproved RBAC administrator role to Deployment in that group. The test grant/trust/assignment were removed and the role restored. Protected bootstrap resources remained denied in this test. |
| 8. Credentials/recovery/repeatability | **Partially qualified** | Expired AWS assertion rejected; fresh assertion exchanged. Trust removal rejected new exchange while an issued Azure token still read the workload group. After Contributor removal, a new token was denied and an existing token lost its read after about 77 seconds; the grant was restored and access recovered. An interrupted Terraform apply released its lock and converged after reapply; the runtime fixture completed a second create/removal cycle. Actual 24-hour Azure token expiry and automated renewal remain untested. |

## Findings and required follow-up

| ID | Observation | Status / next action |
| --- | --- | --- |
| AZIAM-001 | After a successful role-description update, refresh and an immediate plan still returned the original description. A later direct read and Terraform plan converged without another apply. The exact convergence interval and underlying cause were not measured. | Resolved for this run. Add bounded read-only convergence checks to a reusable live runner; retain each difference and fail on unexpected drift or timeout. No provider defect is established. |
| AZIAM-002 | Entra reported an access-token lifetime of 86,399 seconds even though the source assertion was requested for 300 seconds. | Partly measured in chunk 8: an expired assertion failed exchange; fresh assertion succeeded; trust removal blocked a new exchange while an existing Azure token still worked. Contributor removal blocked a new token and cut off an existing token after about 77 seconds in this run. Actual token expiry at 24 hours was not observed. Human access has a separate two-hour request cap; no human access flow was tested. |
| AZIAM-003 | **Confirmed workload-scope escalation.** The direct test initially used a subscription-level role-definition endpoint and returned 403. The same role accepted a workload-scoped update. Deployment added role-assignment write/delete to the approved runtime role; its runtime identity then assigned RBAC administrator to Deployment in the workload group (201). A protected bootstrap identity write still returned 403. | Failed acceptance. The unapproved grant, runtime trust and assignment were removed, and the role restored before the fixture was destroyed. Do not enable experimental delegation for a customer. Redesign runtime IAM authoring/grant control and repeat direct plus transitive tests before claiming the boundary. |
| AZIAM-004 | The first live runner stopped on a non-empty plan and left temporary access/resources behind; tracked status still said Azure had never been tested. | Checkpoint reconciled. Build resumable stages, explicit plan-difference handling, cleanup journaling, and token refresh before relying on unattended execution. The module examples do not provide that executor. |
| AZIAM-005 | Terraform's runtime custom-role deletion step took 7m44s; direct administrator and Deployment reads already returned 404 while it was waiting. Retirement of a bootstrap-owned delegation definition later took 10m13s. Both applies ultimately exited successfully; runtime state was empty and the bootstrap plan had no changes. | Timing finding, no defect established. Budget for IAM convergence, stream durable logs during waits, and retain separate cloud readback and Terraform completion evidence. |
| AZIAM-006 | Concurrent test scripts saved the same JSON report as a whole file, overwriting detailed trust/grant events. Their terminal output retained statuses and timing, and final cloud readback plus a no-change bootstrap plan confirmed restoration. | Runner defect. Use an append-only event log or a single writer with file locking; preserve request IDs for every future credential test. The current report explicitly marks reconstructed observations. |

## Chunks 7–8 live follow-up

The ignored local report at `.local-validation/2026-12-09-iam-protection-lifecycle/report.json`
contains request IDs, response statuses, timestamps and sanitized request bodies
for the direct and transitive probes. Concurrent test scripts overwrote the
detailed trust/grant events; their observed statuses and 77-second interval were
reconstructed from command output without request IDs.
The test used the Development AWS account and Sandbox Azure subscription, with
separate administrator, Deployment and runtime identities. Administrator control
requests established that the protected mutation payloads were valid. The direct
matrix returned authorization denials for Deployment/support identities and trust,
protected role definitions (including removal of protected assignable scopes),
existing grants, condition removal, self/human grants, and out-of-scope grants.

The indirect result is decisive for the workload boundary: the runtime role can
carry new authorization operations while keeping its allowlisted GUID. Its
assignment to a caller-controlled runtime identity then provides an unconditioned
path to a workload-scope RBAC administrator grant. The experiment did not show
access to the bootstrap group; that narrower denial does not make the broader
runtime delegation safe. The test grant was verified absent before Terraform
removed the runtime fixture. Experimental delegation was retired through a
reviewed four-resource bootstrap plan.

The credential tests separate three events. A 60-second AWS assertion failed
exchange after expiry; a fresh assertion succeeded with an Azure token lifetime
of 86,399 seconds. Removing Deployment federation blocked a new exchange, but a
previously issued Azure token still read the workload group. Removing Contributor
made a newly issued token fail its workload read; a prior token continued briefly
and returned 403 about 77 seconds after grant deletion. The grant and trust were
restored; workload access recovered. These observations do not establish a
universal revocation time or a two-hour effective human cutoff.

Cleanup removed the temporary runtime identity, custom role and assignment,
experimental delegation, test control identity and role, both Development AWS
roles, and AWS outbound federation. The Deployment trust now points to a
removed test role. The retained Azure bootstrap, state account and inert support
sentinels matched an empty Terraform plan after cleanup. Local test tokens were
deleted; issued Azure tokens cannot be assumed invalidated.

A separate Blob backend key held an intentionally interrupted `terraform_data`
apply. Terraform exited nonzero, released the state lock, reported a change on
its next plan, then converged with a clean apply. A final plan was empty, destroy
succeeded, and state list was empty. The state blob/history remains subject to
the account's retention settings. The examples still lack automatic assertion
renewal, and the issued Azure token's 24-hour expiry was not observed.

Terraform documents status 2 from `plan -detailed-exitcode` as a successful plan
with changes; only status 0 proves an empty plan. See the
[Terraform plan reference](https://developer.hashicorp.com/terraform/cli/commands/plan#detailed-exitcode).
This distinction does not justify accepting a persistent difference.

## Dynamic runtime-IAM guardrail experiment

On December 9, a separate administrator-run policy probe tested the role-content
side of AZIAM-003. A disposable subscription policy targeting one test role name
allowed ordinary DNS-read role creation (201) and denied a later
`roleAssignments/write` edit (403 `RequestDisallowedByPolicy`). A second policy
assigned at the workload group removed the name filter: role creation and a
renamed DNS-read update returned 201, while exact IAM write,
`Microsoft.Authorization/*`, and `*` actions returned three policy denials.
All probe definitions and assignments were deleted and read back as
absent; the disposable roles were deleted and read back as absent. The append-only journal and scripts are retained locally under ignored
`.local-validation/2026-12-09-dynamic-runtime-iam/`.

This preliminary probe established a useful Azure Policy mechanism for the
tested requests, not a complete runtime-IAM boundary. It used the sandbox
administrator; the later split-authority follow-up below tested Deployment-token
enforcement, policy tampering, and a Terraform run. Broader role content remains
open. Role-assignment policy aliases and ABAC conditions expose role IDs and
principal attributes but not the referenced role definition's permissions.
That did not satisfy the original requirement to prevent all additional
workload IAM administration. The revised native proposal explicitly assesses
that residual workload authority; it does not reinterpret these probes as a
complete ceiling.
The original direct-delegation chunk 7 test failed. The
[dynamic IAM record](../dynamic-runtime-iam.md) describes the later sandbox
follow-up and remaining acceptance gates. Runtime IAM grants are absent from
the current baseline.

## Current fixture procedure and retained evidence

The old direct-delegation flags and controller procedure have been removed.
Use the [current native fixture guide](../../examples/byoc-runtime-iam-fixture/README.md)
and [native proposal](../dynamic-runtime-iam.md) for the next qualification. The
baseline bootstrap does not install the replacement runtime IAM grants, so that
fixture cannot currently complete as Deployment. Do not substitute an admin
apply or a customer runtime IAM pipeline for that missing implementation.

Historical state, logs, plans, and drivers remain under ignored
`.local-validation/2026-12-09-iam-live/` and the later evidence directories named
below. They are not public runnable acceptance instructions. Reconcile retained
resources and inspect a saved plan before another sandbox run; keep tokens and
state out of published artifacts.

## Historical split-authority runtime IAM follow-up (discarded)

The December 9 sandbox follow-up used a separate, protected controller identity
and a workload-group Policy. Deployment Terraform created and edited a runtime
DNS-read role and workload identity without a direct assignment. The controller
validated and granted that role, then repeated the cycle with a new role ID not
listed in bootstrap. Direct RBAC Administrator grants, unsafe role edits, policy
or controller-federation writes, and a transitive runtime-identity RBAC grant
returned authorization or Policy denials. The controller rejected a built-in
administrator role and a customer-defined privileged custom role. A second
role-definition API version still enforced the Policy. The immediate plan after
the harmless edit showed propagation lag; the second bounded read-only retry
returned status 0. Azure rejected a multi-permission-block role with 400, so
that variant did not test the authorization boundary.

The controller assignment was removed before Terraform destroyed the runtime
fixture. Azure readback showed its role and identity absent and no test RBAC
Administrator or controller-created runtime assignments remaining. Terraform
completed the three-resource destroy after 9m31s. The two AWS test roles were
removed and outbound federation restored to its original disabled state. The
reviewed eight-resource Azure bootstrap retirement apply and final no-change
plan are recorded in local Terraform logs and cloud readback. Evidence and sanitized
request IDs are in ignored `.local-validation/2026-12-09-dynamic-runtime-iam2/`.

The results qualify only the tested, now-discarded software mechanism. They do
not prove the revised native boundary. Both AWS source roles were administered
from the same lab workstation; no hosted independently isolated controller or
authenticated request API was qualified.

## Native proposal revision and source cleanup

On December 9, the MVP direction changed to native Azure controls, with dynamic
runtime roles and assignments still managed by Braintrust's deployment workflow.
Customer-managed runtime IAM is outside the MVP. The source cleanup removed the
controller script/security tests, its managed identity/federation/role/grant,
configuration and outputs, ABAC wiring, experimental role-author delegation,
and the paired Policy resources. The native Policy findings above remain valid
within their measured scope, but no production governance policy is installed.
The Terraform fixture now declares its own native assignment instead of emitting
a controller request. The current bootstrap does not yet grant its runtime IAM
permissions.

This revision changes code and the proposal; it does not add live IAM grants or
rerun native escalation tests. Earlier cloud cleanup had already removed the
temporary resources; the retained bootstrap, state, and inert sentinels remain.
The original chunk 7 result remains a failed acceptance test. The replacement
native workload authority requires a new explicit assessment and live run,
including possible human-grant bypass. Neither the CSP limitation nor removal
of the controller changes that finding into a pass.

See the [native authority assessment](../dynamic-runtime-iam.md) for controls,
remaining exposure, and the next sandbox gates. Automatic renewal, actual
Azure-token expiry, full AKS/Loop, and human-session expiry remain open.

Local verification after source removal passed with Terraform 1.17.2 and
AzureRM 5.16.0: formatting and validation in all three bootstrap/fixture
directories, three bootstrap mock tests, and two native-fixture mock tests.
The repository diff check and local documentation-link checks also passed.
These checks use no cloud credentials and establish no new live permissions.

## December 10 functional checkpoint

The multi-group native implementation was functionally exercised and then
paused at the user's request before internet loss. Both full infrastructure
applies exited after a graceful interrupt and released state locks. Provisioned
resources/state/evidence are retained; cloud provisioning may continue. No
current protected-boundary or transitive escalation matrix was run. See the
[functional evidence](functional-qualification.md) and
[resume checkpoint](checkpoint-2026-12-10.md). Prior failed security findings
and the retired controller's limits above remain historical evidence.

## Resumed December 10 functional evidence

Deployment completed the runtime lifecycle in three enrolled groups and two
full data planes with no-change plans. Native AKS user login, first-deploy
PostgreSQL restart, Helm install/upgrade and synthetic application insert/fetch
passed. Org routing stayed unchanged. Concrete CMK/assignment attributes and
Azure operation-ordering failures were fixed; partial-state recovery and bounded
fresh-plan retries were recorded. This is functional evidence only. Both workload states and all fixture states were empty after removal; cloud
readback confirmed retained empty groups and service-managed node-group removal.
Temporary AWS access was removed and outbound federation restored disabled.
Cleanup details and the held direct/transitive security gate are in the
[qualification ledger](functional-qualification.md).
