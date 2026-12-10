# Deployment sandbox validation

[Back to overview](README.md#start-here) · [Deployment contract](deployment.md)

**December 9, 2026 checkpoint:** Chunks 3–6 passed, chunk 7 found an IAM
escalation path, and chunk 8 measured credential and recovery behavior. This is
one isolated IAM/state fixture using Terraform 1.17.2 and AzureRM 5.16.0 from
implementation checkpoint `08b1c74`. It does not qualify the full data-plane
module, protected-IAM enforcement, human support access, or a customer bootstrap.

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
open. More decisively, role-assignment
policy aliases and ABAC conditions expose role IDs and principal attributes but
not the referenced role definition's permissions. Raw assignment write access
therefore cannot be accepted for Deployment under the dynamic-role requirement.
The original direct-delegation chunk 7 test failed. The
[dynamic IAM record](dynamic-runtime-iam.md) describes the later sandbox
follow-up and remaining acceptance gates. Runtime IAM remains off by default.

## Historical direct-delegation fixture procedure

The following procedure describes the earlier implementation checkpoint and
is retained to interpret its evidence. The current preview branch removed the
failed `enable_experimental_runtime_iam` flag and direct assignment resource;
use the [split-authority instructions](dynamic-runtime-iam.md#running-the-sandbox-controller)
for a new run.

Use the [bootstrap example](../examples/byoc-bootstrap/README.md) and
[runtime example](../examples/byoc-runtime-iam-fixture/README.md) in isolated
working directories with separate state. Preserve sanitized command logs and
request IDs outside Git. Never put JWTs in Terraform variables or saved plans.

1. Confirm the exact AWS account, Azure subscription/tenant, administrator and
   selected versions. Review a fresh saved bootstrap plan. Start with runtime
   delegation disabled; enable it separately for the runtime fixture and review
   that plan. Keep a record of the original AWS federation setting.
2. Obtain an RS256 AWS assertion from the exact dedicated source role, using
   `AWSIdentity` subject mode and `api://AzureADTokenExchange` audience. Keep it
   in a mode-0600 temporary file. Configure `ARM_USE_OIDC=true`,
   `ARM_USE_CLI=false`, `ARM_USE_MSI=false`, `ARM_USE_AZUREAD=true`,
   `ARM_OIDC_TOKEN_FILE_PATH`, and the bootstrap's client, tenant and subscription
   IDs. Clear inherited alternative credential variables. Renew the assertion
   before each Terraform invocation; long-running renewal remains unqualified.
3. Configure an `azurerm` backend with `use_oidc=true`, `use_cli=false`,
   `use_azuread_auth=true`, and the Deployment client ID. Use separate keys for
   the state probe and runtime fixture. The fixture's caller-object precondition
   must pass as Deployment. Check allowed-container access and a valid
   administrator-created second-container denial.
4. Run the runtime lifecycle below. Make only a harmless description change
   between the first apply and update. Inspect every non-empty plan. If the only
   difference is the expected description, retry reads/plans at a fixed interval
   with a recorded deadline; do not reapply to conceal propagation. Timeout or
   any other difference is a finding. The December 9 resumed plan returned 0.

   ```bash
   terraform init -backend-config=backend.json
   terraform plan -out=create.tfplan
   terraform apply create.tfplan
   # Edit only roles/dns-reader.json's description; review the update plan.
   terraform plan -out=update.tfplan
   terraform apply update.tfplan
   terraform apply -refresh-only
   terraform plan -detailed-exitcode
   terraform plan -destroy -out=remove.tfplan
   # Review: only the fixture identity, role, assignment and caller marker.
   terraform apply remove.tfplan
   terraform state list
   ```

5. Confirm deletion by administrator readback, then remove the state-only probe
   under Deployment. As bootstrap administrator, set
   `enable_experimental_runtime_iam=false`; review/apply only the two delegation
   assignments and two definitions being removed. Check bootstrap has an empty
   plan. Delete the run's temporary AWS roles/policies, restore the original
   federation setting, and remove local assertions. Inventory retained Azure
   resources and do not claim immediate token revocation.

Each invocation above requires a fresh valid assertion. The commands describe
the manual procedure; automatic renewal, bounded convergence and negative-test
execution are follow-up work, not supplied by the examples.

## Checkpoint cleanup and retained resources

- Runtime identity, custom role and assignment: removed under Deployment, with
  administrator absence checks. The state-only Terraform probe was also removed.
- Experimental authoring/delegation: both grants and both custom definitions
  removed through bootstrap Terraform; the resulting bootstrap plan was empty.
- Both temporary AWS roles and inline policies: removed; outbound federation
  restored to its original disabled setting. Local source assertion removed.
- Azure resources retained deliberately: protected bootstrap group, empty workload
  group, Deployment identity/exact trust, state account/containers, and the inert
  Observer/Diagnostics/Support Activation sentinel group, identities, metadata
  roles and assignments. Contributor on the workload group and the state-container
  grant remain; the trusted temporary AWS role no longer exists.
- Bootstrap state remains protected locally. Workload state blobs/history remain
  in the versioned account with 30-day soft deletion. No state account, container
  or resource group was deleted. Existing Azure token invalidation was not tested.

Raw identifiers, timestamps, request IDs, plans and sanitized logs are retained
locally under the ignored `.local-validation/2026-12-09-iam-live/` directory.
The local checkpoint also preserves the manual drivers. Raw logs/state/JWTs are
not public validation artifacts. Before another run, reconcile the retained
fixture and restore only the explicitly reviewed experimental grants/access.

## Split-authority runtime IAM follow-up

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

This qualifies the **tested sandbox mechanism**, not a production controller or
full protected-IAM boundary. The controller CLI has no hosted, independently
isolated execution environment or authenticated request API; both AWS source
roles were administered from the same lab workstation. Its assignment grant is
powerful, and the current role-content policy is deliberately narrow. Full
customer use, AKS, support roles, automatic credential renewal, and recovery
still require separate work. See the [dynamic IAM record](dynamic-runtime-iam.md).
