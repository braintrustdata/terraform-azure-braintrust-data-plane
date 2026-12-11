# Bootstrap and Deployment functional qualification

[Overview](README.md) · [Native IAM model](dynamic-runtime-iam.md) · [Historical validation](validation.md)

**December 10, 2026: paused at user request; functional qualification incomplete; security acceptance deferred.**
The user authorized implementation and normal functional checks for bootstrap,
Deployment, storage/evidence, integration, renewal/recovery, and packaging. The
direct/transitive security matrix is reserved for a later cybersecurity stage.
Passing functional checks does not imply that the bootstrap or scope boundary
has passed security acceptance.

## Fixed scope

- Customer bootstrap enrolls groups. Deployment does not create additional
  groups at subscription scope. Adding a group requires a bootstrap update.
- One bootstrap per region supports multiple data planes. Runtime roles remain
  dynamic and module-managed. Human access will cover enrolled scopes across
  regions while retaining Observer/Diagnostics permission and timing limits.
- No custom assignment controller or customer-managed runtime IAM pipeline.
- Deployment uses designated state/evidence data paths; protecting bootstrap
  means protecting configuration, identity/trust, protected grants, and its own
  backend, not forbidding required workload-state writes.

## Work and current evidence

| Stage | Evidence / status |
| --- | --- |
| Multiple enrolled groups | Implemented managed/existing group inputs, stable default migration, scoped grants, and independent state/evidence outputs. Local configuration tests pass. Fresh two-group Azure bootstrap applied, then a third customer-supplied group enrolled through a reviewed additive update without changing the first two groups. |
| Native Deployment IAM/data | Opt-in package installed in the functional sandbox. Normal identity/role/assignment creation passed in both groups; harmless role edits and no-change passed in both. No security-denial or escalation conclusion. |
| State and evidence | OIDC backend init/write and structured evidence uploads ran through the new executor in both groups. Live state-lock contention, interruption, released lease, reapply and no-change passed; no force-unlock was needed. |
| Actual infrastructure/application | Two infrastructure plans reviewed as Deployment. First AKS, pools, Redis, storage and supporting IAM created; first PostgreSQL and portions of the second plane were still provisioning when both applies were interrupted at the user's request. State locks released. Helm/app installation did not start. Azure Loop code is an unmerged dependency with an unfinished installer image pin and is disabled. Full application and Loop acceptance remain open. See the [pause checkpoint](checkpoint-2026-12-10.md). |
| Renewal and interrupted operations | Executor implements atomic assertion refresh, child auth isolation, interruption on refresh failure/timeout, local/cloud journaling, and assertion cleanup. Focused local lifecycle tests pass; live renewal/exchange after the initial AWS assertion expired passed. Full Azure-token lifetime/provider/backend renewal remains unobserved. |
| Packaging | Examples and runbooks updated for enrolled groups, native execution, prerequisites, and retained resources. Pause checkpoint saved; full infrastructure/application completion, repeatability and final resource cleanup remain pending. |
| Direct/transitive security gate | **DEFERRED.** No protected-resource mutation, unapproved-group denial, privileged-role assignment, policy-tamper, or equivalent adversarial runtime-identity probe is part of this run. |

The live run uses the authorized BYOC Sandbox Azure subscription and BYOC
Development AWS account; exact bindings are recorded in the ignored manifest.
Ignored evidence is under `.local-validation/2026-12-10-functional/`: append-only
stage/operation journals, saved plan summaries, Terraform logs/state, and pinned
dependency metadata. Assertion files are temporary and removed by the executor;
raw state, plans, API keys, and licenses are not public validation artifacts.

## Deferred security acceptance

After functional qualification, explicitly run the agreed direct and transitive
tests against bootstrap identity/trust, delegation definitions and grants,
storage/account configuration, policy assignment/exemptions, and unapproved
groups. Record additional authority inside enrolled groups and possible alternate
human grants. Re-test native Policy behavior and all usable definition endpoints.
Do not reuse retired-controller denials or a prior narrower grant model as proof.

## Completion and cleanup record

Paused at the user's request before loss of internet connectivity. Both active
Terraform applies received a graceful interrupt and released their remote state
locks. The waiting Helm launcher was stopped before any chart installation.
No assertion files remain. Azure resources, bootstrap state, workload backends,
evidence and fixtures are deliberately retained. Azure may complete already
accepted creates after the client exits. Reconcile remote state and cloud
inventory, import completed resources missing from state if needed, and create
fresh plans before continuing. Do not replay pre-pause saved plans.

Temporary AWS source-role/federation cleanup is recorded in the ignored run
manifest. Re-establish only that test source when resuming. The later security
gate remains deferred. See the [checkpoint](checkpoint-2026-12-10.md) for the
resume order and exact retained-resource record location.

## Provisioning findings

- The first full apply started storage and PostgreSQL before their encryption
  identities had Key Vault grants. Storage reported `KeyVaultAuthenticationFailure`;
  PostgreSQL reported `AzureKeyVaultKeyNameNotFound` (missing key or identity Get
  access). Add explicit dependencies on the existing CMK assignments. Native RBAC
  propagation can still require a bounded retry; ordering alone is not a latency
  guarantee.
- The first apply confirmed ABAC denials where existing PostgreSQL and application identity assignments omitted
  `principal_type = "ServicePrincipal"`. The native conditioned delegation checks
  this request attribute, so managed-identity assignments must include it.
- The local integration of current Helm main and the pinned Loop PR applied
  without conflicts. Its unit, multi-cloud render and lint suite passed.
- The Loop installer dependency still has an unfinished image pin; Loop stays
  disabled and no successful Loop execution is claimed.

- Deployment obtained the AKS **user** kubeconfig, authenticated with native
  kubelogin workload federation, and listed all five nodes as Ready. No personal
  Azure session or cluster-admin kubeconfig was used as permission evidence.

## Integration inputs

The ignored dependency manifest pins Terraform Loop PR #42 at
`48ed5fef8097b9f85a0542b40dfb2d3df340126b`, AKS authentication at `0560eb2`,
and isolated Helm main `0edb0dcb461f91b61d9bf2fccf89f17afcced7db` plus Loop
PR #144 at `b90ba4a550492da3e722dac7d7c929df2f9f1d28`. No upstream PR was
merged or published by this run. Local Loop mocks and installer tests passed;
its missing image pin remains a runtime blocker. Legacy Azure Cache for Redis
and a Managed Redis migration remain a new-customer compatibility concern.

## Operational recovery

An inert Terraform marker held the second fixture's Blob state lease. A
concurrent plan detected the active lock. The executor was interrupted,
Terraform released the lease, a fresh plan/apply converged, and the next plan
returned exit code 0. The marker was then removed through a reviewed plan.
This exercised ordinary interruption and recovery without force-unlock or
access to another plane's state.

Storage observation confirmed enabled versioning and 30-day blob/container soft
deletion. Deployment listed its own state versions in both containers and
restored/deleted a disposable marker blob from a historical version. No actual
Terraform state rollback was performed. The bootstrap administrator's management
role alone did not provide blob-data read access; evidence-reader/auditor access
was not added as part of this run. Successful executor uploads are recorded by
operation completion and the structured local journal.
