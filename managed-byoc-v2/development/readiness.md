# Deployment readiness assessment

[Maintainer records](README.md) · [Deployment contract](../deployment.md)

**December 11, 2026:** Deployment is a credible sandbox-qualified identity and
permission foundation for the tested configuration. It is not yet the final
customer deployment package. The native Azure workload IAM tradeoff is accepted;
there is no remaining requirement to emulate an AWS permissions boundary with
a custom controller.

## Confirmed evidence

| Area | Evidence and limit |
| --- | --- |
| Bootstrap and enrollment | Fresh JSON-backed bootstrap at `9bc0463` created 46 resources across two managed groups and one existing-group enrollment; cloud readbacks matched and the first subsequent plan had no changes. All test resources were removed; see the [fresh provisioning record](bootstrap-provisioning.md) |
| Runtime IAM | Dynamic role/identity/assignment lifecycle in three groups without a fixed role-ID inventory |
| Infrastructure and application | Two infrastructure lifecycles and no-change plans; first-plane AKS/Helm/application checks. Some runs required recovery/retries; these are not fresh qualification of the final catch-up PR heads |
| Protected scopes | Sampled direct and transitive probes denied bootstrap and unrelated-group reads/writes; role-scope expansion and async move validation denied destination access |
| Residual workload authority | A controlled pre-existing privileged custom role enabled runtime-to-Deployment RBAC Administrator escalation inside an approved group; accepted for the MVP |
| State and recovery | Lock contention, interruption, convergence, version/restore checks, and retirement evidence; actual bootstrap-state blobs were not tested because sandbox bootstrap state was local |
| Credential lifecycle | Source assertion refresh and re-exchange were exercised. Full Azure token/provider/backend turnover was not observed; federation key-cache failures were intermittent after re-enabling AWS federation |
| Cleanup | Security fixtures/access removed; three enrolled groups empty; bootstrap plan had no changes at completion |

Sources: [functional ledger](functional-qualification.md),
[security pass and accepted decision](security-gate.md#accepted-mvp-workload-iam-tradeoff),
and [historical lifecycle limits](validation.md). These are recorded test results,
not a new assertion that the cloud has not changed since completion.

## Packaging and source of truth

- `modules/byoc-bootstrap/` is a standalone submodule in this repository. The
  data-plane root does not call it; customers apply it first with separate state.
- Bootstrap consumes module-local custom-role permission JSON, the native Policy
  rule, and an assignment-condition template. HCL retains IDs, names, scopes,
  assignments, and dependencies. The [permission guide](../permissions.md) is the
  review entry point; this catalog is not a fixed runtime-role inventory.
- `examples/byoc-deployment/` reads `terraform output -json` from bootstrap for
  identity/scope/backend configuration. That JSON is not a role-definition bundle.
- The runtime IAM fixture has a sample DNS role JSON. It is a test input, not
  the bootstrap policy source.
- [AWS's standard managed BYOC installation](https://github.com/braintrustdata/terraform-aws-braintrust-data-plane/blob/main/managed-byoc/README.md#from-review-to-deployment) uses a generated customer-specific
  CloudFormation package. Azure's current Terraform submodule is a real packaging
  difference; do not document a nonexistent Azure generated-installer workflow.
- Existing `validation_status` and some Terraform descriptions still carry the
  earlier deferred-acceptance wording. Align these metadata strings during the
  packaging pass; they are not authoritative evidence of the current decision.

The [reviewed Observer and Diagnostics definitions](human-permissions.md) are
now wired into a separate bootstrap opt-in. The [routine Observer pass](observer-routine.md)
created/read back all five corrected definitions and exercised group-only ARM,
AKS, metrics and expected denials using a disposable service principal. The
collected-log role now uses workspace table query permissions after Azure
rejected the earlier resource-log action. Named human sign-in, Diagnostics
operations/log queries, activation/expiry, and escalation tests remain deferred;
this does not expand Deployment's live-tested scope.

The [permission extraction record](permission-extraction.md) captures the
permissions-preserving refactor: required local checks passed and the retained
bootstrap's read-only plans had identical values for all 46 resources, with zero
changes before and after. No infrastructure was provisioned.

## Catch-up dependency snapshot

The [Azure Terraform and Helm catch-up tracker](https://app.notion.com/p/braintrustdata/Azure-Terraform-and-Helm-catch-up-tracker-432f7858028981b3b379e1ae572cf149)
was reviewed on December 11. GitHub confirmed PRs #43–#47 remained open and
unmerged, targeting `v2`; #47 remained draft. The module's planned 2.0.0 release
and BYOC V2 identity work are separate version tracks.

| Dependency | Why Deployment needs another pass |
| --- | --- |
| [AKS authentication #43](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/pull/43) | Recheck fresh Entra/local-accounts-disabled creation through Deployment rather than the administrator test actor |
| [Platform grants #45](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/pull/45) | Confirm the reduced platform identity still provisions/scales AKS and supports storage and secret mounts |
| [Ordering #46](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/pull/46) | Its current revision needs a fresh lifecycle; it includes #44 extension ordering and overlaps #45's management-grant prerequisite |
| [Terraform/AzureRM baseline #47](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/pull/47) | Qualification remains in progress; recheck the integrated bootstrap/provider/backend path against the final pins and constraints |
| PostgreSQL configuration lifecycle | `ServerIsBusy` during create/configuration resets/destroy remains unresolved; earlier retries do not establish root cause or a supported fix |
| Azure Managed Redis | Replacement service/network/connection wiring can change identities, role requirements, secrets, and Helm values; tracker lists work in progress |
| Workload/chart integration | Secret mounts, Blob operations, Brainstore cache/placement, Gateway, and Front Door/Private Link ingress still need the final reproducible example and runtime qualification |
| Separately tracked work | Outpost production execution, workforce/PIM/human profiles, and Loop remain independent of completion of the base Deployment gate |

## Qualification after the final catch-up integration

1. Select the reviewed module/chart revisions and provider locks. Reconcile
   overlapping AKS/order changes and keep a reproducible Terraform-to-Helm example.
2. Apply regional bootstrap as the customer administrator. Execute the workload
   lifecycle using only the registered Deployment identity, including a new
   plane, an additional enrolled group, upgrade, no-change plan, and retirement.
3. Exercise the changed service operations: AKS creation/scaling, secret and Blob
   access, storage placement, Redis connectivity, PostgreSQL initialization and
   teardown, Gateway, and supported ingress. Record native-service retries and
   failures separately from authorization failures.
4. Reconcile actual grants and identities against the contract. Repeat affected
   bootstrap/unapproved-scope and transitive checks where new roles, services,
   delegated identities, API paths, or provider behavior alter the operation set.
5. Complete full Azure-token/provider/backend renewal, key-cache/rotation and
   interrupted-operation recovery, and qualify the production executor adapter.
6. Qualify Observer, Diagnostics, PIM, and actual human expiry separately. The
   accepted workload IAM authority is not an independent human-approval guarantee.

Documentation changes do not close these runtime qualifications. Customer shared-
subscription use also requires its own inherited-grant and integrated lifecycle
qualification. Avoid expanding the validated operation set solely from passing
static checks or a previous combined sandbox run.
