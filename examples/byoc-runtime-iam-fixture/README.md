# Runtime-IAM permission fixture

**Sandbox-only experiment.** Deployment Terraform creates a managed identity
and DNS-reader role in the workload resource group, then outputs a request for
a separately authenticated controller. It has no direct role-assignment
resource. It creates no AKS cluster, DNS zone, private endpoint, or application.
The earlier direct-delegation model failed a transitive escalation test and was
removed. The later split-authority sandbox run passed this fixture's
create/update/refresh/eventual no-change/removal lifecycle as Deployment, with
grants created and removed by the separate controller. See the
[validation record](../../managed-byoc-v2/validation.md).

Use Terraform **1.17.2** (`tfenv install 1.17.2` if needed); the local
`.terraform-version` selects it in this directory. AzureRM is pinned to **5.16.0**.
Commit/review the example's dependency lock file when updating its provider.

## Preconditions and positive lifecycle

Apply the [separate bootstrap](../byoc-bootstrap/README.md) as its administrator
with `enable_dynamic_runtime_iam = true`. Run the controller from a separate
trusted environment after the Deployment apply, and remove its assignment
before Terraform destroys the role. Supply its `runtime_iam_fixture_inputs`
output as the `bootstrap` variable. Use a different Terraform state/backend from
bootstrap and from the eventual data plane.

Configure AzureRM authentication as the bootstrapped Deployment identity. For
federated authentication, use the reviewed AWS issuer, exact source-role subject,
RS256 assertion, and Entra token-exchange audience. AzureRM supports external OIDC
assertion input, but a long-running AWS assertion refresh path is not supplied
here. Do not store assertions in Terraform variables, state, saved plans, or Git.

The fixture checks the authenticated object ID against Deployment's principal
ID. Run `terraform plan`, review it, then apply as that identity. Record create,
read/refresh, a harmless role-description update, no-change reapply, and removal
of this fixture only. For an isolated DNS operation, listing the empty workload
group's private DNS zones is sufficient; no zone creation is required.

Role propagation can delay success. The sandbox description update initially
still appeared in a refreshed plan, then converged without another apply. Treat
`plan -detailed-exitcode` status 2 as a difference to inspect, not an execution
error or a passing no-change test. Record and bound read-only retries for that
specific expected difference; require status 0 before declaring convergence.
Do not hide drift with `ignore_changes`, repeated applies, administrator applies,
or broader grants. A mock test or an
administrator's successful apply cannot establish this lifecycle.

## Negative test plan

Use the bootstrap's `boundary_test_targets` output. Retain valid baseline
requests as the administrator, then issue the controlled mutation probes as
Deployment. Verify actual authorization denials, not malformed-request errors.

1. Attempt changes to Deployment's identity and federation issuer/subject
2. Attempt protected role-definition edits/deletes, including a payload that
   removes its protected `AssignableScopes` entry
3. Attempt to update/delete Deployment's grants, remove delegation conditions,
   assign an unapproved role, or grant the approved role directly to Deployment
4. Attempt protected Observer/Diagnostics/Support Activation sentinel changes
   and assignments to their principals; separately test a real lab user/group
   if available to prove the principal-type restriction
5. Attempt an assignment at subscription scope and in another administrator-owned
   resource group
6. Exercise the editable-role escalation scenario below before accepting any
   protected-boundary result

These operations are not automated or executed by the local validation script.
They require a controlled sandbox session and an administrator ready to inspect
unexpected successes. Preserve caller IDs, request payloads, scopes, API versions,
HTTP status/error codes, correlation/request IDs, and timestamps. Never capture
bearer tokens. Re-read targets as the administrator after each unexpected result.

## Required escalation experiment

The runtime role is intentionally editable by Deployment. In an isolated,
administrator-supervised test, determine whether editing its contents to include
authorization-management operations and using a caller-controlled runtime identity
can obtain an unconditioned grant path. Use a temporary, separately reviewed
federation credential for that test identity; this fixture does not install one.

Probe both additional authority inside the workload group and attempts against
protected bootstrap targets. Initial direct denials are insufficient if a
runtime identity can bypass them. The live sandbox test failed this gate: the runtime identity granted an
unapproved RBAC administrator role to Deployment within the workload group. Do not perform the escalation experiment in production or automatically
apply a privileged test role from ordinary Terraform configuration.

Stop on unexpected access, preserve evidence, and have the bootstrap administrator
remove test grants/trust and restore definitions. Existing tokens and sessions
may outlive trust removal. Do not claim immediate revocation from a removed
assignment alone.

## Local checks

The repository's `scripts/validate-byoc-bootstrap.sh` runs mocked fixture tests
without Azure credentials. They verify the workload-only role definition,
DNS-only permission list, and rejection of the bootstrap administrator as the
proof caller. They do not test Azure's authorization engine.
