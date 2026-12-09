# Deployment sandbox validation

[Back to overview](README.md#start-here) · [Deployment contract](deployment.md)

**December 9, 2026 checkpoint: chunks 3–6 passed within the scope below.** This
is one isolated IAM/state fixture using Terraform 1.17.2 and AzureRM 5.16.0 from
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
| 4. AWS → Entra authentication | Passed for the tested claims | Exact approved AWS role exchanged directly into Deployment; wrong source role and audience returned Entra 401 responses. A different issuer, assertion expiry, renewal and trust removal remain separate coverage. |
| 5. Terraform state | Passed for public-endpoint Entra access | OIDC init/write/read/no-change, native Blob lease collision/release, version metadata and another-container 403. Deployment also received 403 for state-account management read and key listing. Restore/recovery, private networking and live bootstrap-backend isolation remain open. |
| 6. Runtime IAM lifecycle | Passed | Deployment created a managed identity, DNS metadata custom role and assignment; updated the description; refreshed; eventually obtained an empty plan without another apply; then removed all three. Administrator GETs confirmed absence. Runtime-identity sign-in/DNS calls were not exercised. No AKS, DNS zone or application was created. |
| 7. Protected IAM/escalation | Not run | Direct and transitive changes to protected identities, trust, role definitions and grants remain the main acceptance gate. |
| 8. Credentials/recovery/repeatability | Not run | Renewal, expiry/revocation behavior, interrupted-run recovery and a complete second run remain open. Checkpoint cleanup below is not a substitute. |

## Findings and required follow-up

| ID | Observation | Status / next action |
| --- | --- | --- |
| AZIAM-001 | After a successful role-description update, refresh and an immediate plan still returned the original description. A later direct read and Terraform plan converged without another apply. The exact convergence interval and underlying cause were not measured. | Resolved for this run. Add bounded read-only convergence checks to a reusable live runner; retain each difference and fail on unexpected drift or timeout. No provider defect is established. |
| AZIAM-002 | Entra reported an access-token lifetime of 86,399 seconds even though the source assertion was requested for 300 seconds. | Open, chunk 8. Measure effective expiry and cutoff after trust/grant removal; source assertion lifetime must not be reported as Azure session lifetime. |
| AZIAM-003 | Runtime-role contents remain editable, while the assignment condition constrains role IDs and principals. | Open, chunk 7. Test the alternate path through a caller-controlled runtime identity before accepting protected-IAM controls. Keep experimental delegation off outside that test. |
| AZIAM-004 | The first live runner stopped on a non-empty plan and left temporary access/resources behind; tracked status still said Azure had never been tested. | Checkpoint reconciled. Build resumable stages, explicit plan-difference handling, cleanup journaling, and token refresh before relying on unattended execution. The module examples do not provide that executor. |
| AZIAM-005 | Terraform's runtime custom-role deletion step took 7m44s; direct administrator and Deployment reads already returned 404 while it was waiting. Retirement of a bootstrap-owned delegation definition later took 10m13s. Both applies ultimately exited successfully; runtime state was empty and the bootstrap plan had no changes. | Timing finding, no defect established. Budget for IAM convergence, stream durable logs during waits, and retain separate cloud readback and Terraform completion evidence. |

Terraform documents status 2 from `plan -detailed-exitcode` as a successful plan
with changes; only status 0 proves an empty plan. See the
[Terraform plan reference](https://developer.hashicorp.com/terraform/cli/commands/plan#detailed-exitcode).
This distinction does not justify accepting a persistent difference.

## Repeat the small fixture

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
