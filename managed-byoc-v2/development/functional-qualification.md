# Bootstrap and Deployment functional qualification

[Overview](../README.md) · [Deployment contract](../deployment.md) · [Native IAM model](../dynamic-runtime-iam.md) · [Historical validation](validation.md)

**December 10, 2026: functional qualification and cleanup complete for this set. The main security gate was deferred at this checkpoint.**
The [December 11 Deployment-only security pass](security-gate.md) has since
completed. Its measured workload IAM tradeoff was accepted for the MVP; see the
[decision and Microsoft reference](security-gate.md#accepted-mvp-workload-iam-tradeoff).
The remainder of this ledger describes the December 10 checkpoint.
The user authorized implementation and normal functional checks for bootstrap,
Deployment, storage/evidence, integration, renewal/recovery and packaging.
Protected-resource mutation, unapproved-scope denial, transitive escalation and
Policy-tamper tests are reserved for the later cybersecurity stage. Functional
success does not establish protected-scope containment or customer readiness.

## Fixed scope

- Each regional bootstrap creates or enrolls customer-designated workload groups;
  each plane uses one group. Additional groups require a customer bootstrap update.
  Deployment has no subscription-wide group-creation grant.
- Runtime roles stay dynamic and Braintrust/module-managed. There is no assignment
  controller, expected runtime-role inventory or customer-managed runtime IAM
  pipeline in the MVP. Native delegation remains opt-in while security is open.
- Deployment shares authority across enrolled groups. Distinct groups and state
  containers do not isolate planes from that shared identity.
- Bootstrap owns protected identity/trust, definitions, grants and storage
  configuration. Its own state is separate. Deployment deliberately writes its
  workload state and operation evidence in designated bootstrap-account containers.
- Future Observer/Diagnostics scopes cover enrolled groups across regions; actual
  human profiles/PIM are not qualified here. Human requests cap at two hours;
  issued-token and existing-session cutoff require separate measurement.

## Results

| Area | Observed result |
| --- | --- |
| Enrollment | Two managed groups bootstrapped; a third customer-supplied group enrolled through an additive plan. Existing planes/grants were preserved. |
| Legacy compatibility | An isolated legacy-state plan preserved all four moved resource identities, added only a data-plane tag to the existing group, and contained zero replacements/deletes. Refresh was disabled; no legacy bootstrap apply was run. |
| Native runtime IAM | Deployment created, harmlessly edited and removed new identities, role definitions and assignments in all three groups; all fixture states were empty afterward. Each edit converged to a no-change plan. No fixed role-ID inventory update was needed. |
| State/evidence | OIDC backend operations and structured evidence uploads succeeded across the enrolled groups. Versioning and 30-day blob/container soft deletion were observed. Deployment listed state versions and restored/deleted a disposable test blob from a prior version in both initial containers. Actual Terraform state rollback was not performed. |
| Full infrastructure | Two independent 70-resource data planes completed through Deployment; both reached no-change plans. Both PostgreSQL first-deploy restarts passed and reported no pending restart. Native federated AKS user access listed five Ready nodes per plane. |
| Helm/application | First-plane Helm install and metadata upgrade passed with v2.27.0 image defaults. All pods became Ready. Synthetic application insert/fetch passed before and after upgrade through the new endpoint; existing org API routing stayed unchanged. |
| Renewal/recovery | Automatic AWS assertion refresh and positive exchange after the original five-minute assertion expired passed. State-lock contention, handled interruption, released lease, reapply and no-change passed without force-unlock. The actual pause also exercised explicit import/reconciliation of completed-but-untracked resources. |
| Retirement | Synthetic project, Helm release, kept migration artifacts and application pods/PVCs removed. Both 70-resource planes were retired with empty Terraform states. Readback confirmed all three enrolled groups retained and empty, zero fixture role definitions, and both AKS node groups removed by the service. Temporary AWS role absent, original outbound federation disabled, and zero assertion files remain. |
| Retained bootstrap | A final read-only bootstrap plan returned no changes after the workload lifecycle. This checks configuration stability, not resistance to malicious mutation. |
| Local checks | Bootstrap 6, fixture 2, executor 5, root AKS 3/module AKS 8, Loop mock 5 and installer 18 tests passed. Helm unit/render/lint, Terraform validation, formatting and lint passed. Mocks do not prove Azure permissions. |
| Main security gate | **DEFERRED.** No current protected-resource, unapproved-scope, privileged-role, transitive-identity or Policy-tamper matrix was executed. |

The live run uses the authorized BYOC Sandbox Azure subscription and BYOC
Development AWS account. Exact bindings and append-only stage/operation journals
are ignored under `.local-validation/2026-12-10-functional/`. Protected state,
plans, inputs and local secret references are not public artifacts. API keys and
licenses were not committed or printed. Successful executor commands include
successful structured evidence uploads; child output is not copied into evidence.
The evidence writer can overwrite blobs; no immutable/tamper-proof claim is made.
The bootstrap administrator's management role alone did not grant blob-data read;
no new evidence-reader/auditor grant was added in this run.

## Changes required by live testing

1. Storage and PostgreSQL began validating CMK access before their identity grants
   completed. Storage returned `KeyVaultAuthenticationFailure`; PostgreSQL returned
   `AzureKeyVaultKeyNameNotFound`. Add explicit dependencies on the existing CMK
   assignments. RBAC propagation can still require bounded retry.
2. Existing PostgreSQL/application assignments omitted the `ServicePrincipal`
   request attribute required by conditioned delegation. Add `principal_type` to
   those managed-identity assignments; do not weaken the condition to fit them.
3. AKS returned `AnotherOperationInProgress` when an extension and node-pool write
   overlapped. Sequence cluster management-grant prerequisites, user pools and
   extension installation through Terraform dependencies.
4. PostgreSQL returned `ServerIsBusy` for overlapping database/configuration writes.
   Sequence those writes and private-endpoint lifecycle changes. A teardown retry
   was needed after a configuration reset overlapped endpoint deletion; the
   network dependency was added after observing that overlap. The second plane
   completed and converged with
   the corrected dependencies; a further uninterrupted fresh build was not run.
5. Isolate the executor child's Azure CLI cache and disable Terraform CLI/MSI
   fallback. Native kubelogin explicitly uses workload federation. This supports
   caller attribution; the local wrapper is not an untrusted-command sandbox or
   a completed production Outpost adapter.

The pause ended both full applies with handled interrupts and released locks.
Azure later finished accepted requests. Deployment imported the untracked
PostgreSQL servers and second Redis instance. A positive second-cluster login
preceded clearing its interrupted-create marker. Imported write-only password
inputs were privately compared with creation inputs/captured Key Vault state;
values matched before reconciliation. No credential rotation was intended.
See the [historical pause record](checkpoint-2026-12-10.md).

## Pinned integration and remaining limits

The data-plane baseline locally integrates Terraform Loop PR #42 at
`48ed5fef8097b9f85a0542b40dfb2d3df340126b` and AKS authentication at `0560eb2`.
The isolated Helm test combines main `0edb0dcb461f91b61d9bf2fccf89f17afcced7db`
with Loop PR #144 at `b90ba4a550492da3e722dac7d7c929df2f9f1d28` without merge
conflicts. No upstream PR was merged or published by this run.

- Loop remains disabled: its pinned installer has an unfinished image pin. Local
  Loop tests do not qualify sandbox execution, installer authority or live Loop.
- Actual Azure token expiry and Terraform provider/backend renewal across that
  full lifetime remain unobserved. Assertion refresh is a different measurement.
- Production Outpost integration and actual Observer/Diagnostics/PIM, alternate
  human grants and effective session cutoff remain separate qualifications.
- Legacy Azure Cache for Redis remains a new-customer compatibility concern;
  sandbox success does not qualify a Managed Redis transition. The pinned Helm
  chart also warns that its legacy LLM proxy is deprecated; Gateway migration
  was not part of this run.
- Only one Azure region was exercised. Regional bootstrap is the deployment/state
  placement contract, not an RBAC geographic restriction. Shared-subscription
  containment, ingress, private executor connectivity and production sizing are
  not established by this functional run.

## Main security gate and handoff

Next, after the user starts the cybersecurity stage, test direct and transitive
paths to bootstrap identity/trust, protected definitions/grants, account/storage
configuration, Policy assignments/exemptions and unapproved groups. Exercise all
usable role-definition endpoints and identities/delegated execution controlled
by Deployment. Record additional IAM authority inside approved groups and any
alternate human-access path. Do not reuse discarded-controller denials or an old
narrower grant model as evidence for the current package. Assess the measured
result against the native MVP contract before customer security acceptance.

Retained bootstrap, state/evidence and enrolled groups support that later stage.
AKS owns its node groups; service-managed node-group creation/deletion is part
of AKS lifecycle, not permission to create arbitrary sibling groups. Soft-deleted
Key Vault objects follow retention and were not purged. Exact retained resources,
cleanup outcomes and required access re-establishment are in the ignored manifest.

## Final checkpoint

The ignored `qualification-summary.json` and `run.json` mark
`FUNCTIONAL_COMPLETE_SECURITY_GATE_DEFERRED`. Raw evidence includes all original
failures, recovery attempts, successful checks and cleanup readbacks. Retained:
customer bootstrap, regional state/evidence account and containers, and the
three approved empty groups. Removed: both test planes, runtime fixtures,
synthetic project and temporary AWS access. Retention/soft-deleted Key Vault
objects were preserved rather than purged. No cloud operation or monitoring
job is left running by this qualification.

Resume at the main security gate only after the user authorizes that stage.
Re-establish only bounded test access against the retained bootstrap; do not
replay old plans or rerun the fresh-lab setup. No push or upstream merge was
performed.
