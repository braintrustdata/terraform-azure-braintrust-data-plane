# December 10 functional checkpoint

**Historical pause checkpoint. The user subsequently resumed functional work.**
See the [current qualification ledger](functional-qualification.md) for results.
Security tests remain explicitly deferred until the later cybersecurity stage.

## Source and retained evidence

Repository: `iam-development`, existing branch `byoc/v2-design-preview`.
All implementation work is local; no upstream PR was merged or pushed.
The [functional ledger](functional-qualification.md) records results and limits.
Ignored run evidence lives under `.local-validation/2026-12-10-functional/`:

- `run.json`: exact subscription/account bindings, resource names, bootstrap
  inputs/outputs, pause time and temporary-access cleanup results.
- `events.jsonl` and `executor/*/events.jsonl`: durable stage and operation evidence.
- `bootstrap/`: separately owned bootstrap Terraform state and inputs.
- `plane-default/`, `plane-second/`, `fixture-default/`, `fixture-second/`:
  backend configuration and immutable bootstrap-output inputs for each plane.
- `resume-tools/`: copies of the temporary functional drivers; they import
  helpers from `/private/tmp`, so restore those copies there before use.
- Saved plans, protected logs, dependency manifest, and native-tool checksum.
  Raw state/plans and local secret references must remain ignored.

The license and API key came from the user's approved Keychain helper. They
were not committed. The organization is the user's Alex S sandbox. Its existing
hosted API routing was not changed. Do not change routing to run these tests.

## Completed before pause

- Regional bootstrap created two managed workload groups and independently
  scoped state/evidence destinations. A customer-created third group was later
  enrolled with only new-group additions and protected-definition scope updates.
- Native Deployment created identities, dynamic roles and assignments in both
  initial groups, edited harmless role descriptions, and reached no-change plans.
- Deployment created the first AKS cluster and five Ready nodes, obtained user
  credentials, and authenticated through native kubelogin workload federation.
- The first full apply exposed missing managed-identity recipient types and CMK
  grant dependencies. Fixes were implemented; the retry created the previously
  blocked grants and storage. A second fresh infrastructure apply was started
  to test the corrected ordering independently.
- Automatic AWS assertion refresh and positive exchange after initial assertion
  expiry passed. Full Azure token/provider/backend renewal was not observed.
- State lock contention, clean interruption, subsequent convergence and marker
  removal passed. Version history and disposable-blob restore passed in both
  state containers. Actual Terraform state rollback was not tested.
- Local bootstrap 6, fixture 2, executor 5, AKS root 3/module 8, Loop mock 5 and
  installer 18 tests passed. Integrated Helm unit/render/lint checks passed.
  Terraform lint, formatting and validation passed.

## Exact pause condition

Both full Terraform applies were gracefully interrupted and released state
locks. The waiting Helm launcher was terminated before installing the chart.
No local executor or assertion file remains. Infrastructure, fixtures, state and
evidence are intentionally retained. The first plane's PostgreSQL and the
second plane's PostgreSQL/Redis/AKS requests had not completed in the client.
Azure can finish accepted requests after interruption; absence from Terraform
state does not establish absence from Azure. No destroy was run for these planes.
Temporary AWS source-role removal and outbound-federation restoration are
recorded separately in `run.json`; inspect those flags before resuming.

## Resume order

1. Confirm the user has resumed work and retain the security-test hold. Renew
   the designated AWS login and Azure CLI login if needed; verify exact account,
   subscription and tenant against `run.json`.
2. Inspect temporary-access cleanup flags. Recreate only the same dedicated
   AWS test source with bounded trust/token policy expiry and enable outbound
   federation only for this qualification. Verify issuer, subject and audience
   still match the existing Azure bootstrap; do not rerun the fresh-lab setup.
3. Restore helpers from `resume-tools/` into `/private/tmp` if needed. Preserve
   existing run directories and backends. Reacquire native kubelogin using the
   recorded version/checksum if its temporary binary is gone.
4. Pull/inspect each remote state as Deployment and read the Azure provisioning
   states for the exact lab resources. Reconcile completed-but-untracked creates
   through explicit imports into the existing correct backend. Never start by
   replaying a saved plan, rerunning fresh setup, or force-unlocking a live owner.
5. Generate/review fresh plans for both planes and complete normal provisioning
   through Deployment. Confirm no-change, then render/install the current pinned
   chart on the first plane using non-secret Helm handoff values and Key Vault
   references. Test synthetic application writes/readback without org-routing
   changes. The third enrolled group still needs a positive Deployment check.
6. Finish independent lifecycle and retained-resource/cleanup evidence, reconcile
   documentation, and remove temporary test access. Keep security acceptance
   separately deferred until the user explicitly starts that stage.

## Outstanding limits

- No current direct/transitive containment, protected-scope or policy-tamper
  security acceptance. Any broader authority inside enrolled groups is unmeasured.
- Full infrastructure, Helm runtime/application round trip and teardown are not
  complete. First-plane fixes passed partially; fresh second-plane success was
  interrupted before qualification could finish.
- Loop remains disabled: its unmerged installer dependency has a TODO image pin.
- Legacy Azure Cache for Redis remains a new-customer compatibility concern.
- Production Outpost adapter, full Azure token/provider/backend lifetime renewal,
  actual Observer/Diagnostics/PIM and effective human cutoff remain unqualified.

Do not present this checkpoint as completion of all work items 1 through 6 or
customer readiness. The maximum future human request remains two hours.
