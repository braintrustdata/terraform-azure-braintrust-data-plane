# Native runtime-IAM Terraform fixture

**Sandbox fixture; replacement native grants are not installed.** The fixture
declares a workload managed identity, DNS metadata custom role, and native Azure
role assignment in Terraform. It uses Deployment for all three and creates no
AKS cluster, DNS zone, application, or federation credential. The custom
assignment-controller manifest and process have been removed.

The current [bootstrap example](../byoc-bootstrap/README.md) grants only workload
Contributor and workload-state data access. It cannot complete this fixture.
This is a configuration for the next native qualification, not a working end to
end acceptance claim. Do not run an administrator apply to fill that gap.

## Next sandbox run

First assess and implement the grants in the
[native boundary proposal](../../managed-byoc-v2/dynamic-runtime-iam.md).
Customer-managed runtime IAM and a privileged customer pipeline between
ordinary releases are outside the MVP. The fixture's explicit test role GUID
is not an authorization allowlist; repeat with a new role ID without changing
bootstrap when testing the dynamic-role requirement.

Use Terraform 1.17.2 and AzureRM 5.16.0. Supply `runtime_iam_fixture_inputs` from
bootstrap as the `bootstrap` variable. Keep fixture state separate from bootstrap
and the eventual data plane. Configure OIDC provider/backend authentication as
Deployment, with CLI fallback disabled. No automatic assertion refresh is
implemented here; keep assertions outside Terraform variables, state, plans,
and Git. The caller check rejects a bootstrap-administrator permission proof.

After reviewed native grants are installed, record Deployment's create,
read/refresh, harmless role-description update, eventual no-change plan, and
three-resource removal. Confirm cloud readback and native grant cleanup.
Use bounded read-only retries for expected role propagation; inspect status 2
from `plan -detailed-exitcode` and require status 0 for a no-change result.

## Boundary probes and evidence

Test the direct and transitive paths in the native proposal, including unsafe
role edits, existing privileged built-in/custom roles, runtime federation,
protected identities/definitions/grants, policy assignments/exemptions, and
subscription/unrelated-group operations. Attempt equivalent human grants to
check the support-access implications. Record additional workload authority
separately from any escape from the agreed scopes; the former is an explicit
assessment decision, not an assumed denial.

Use inert admin-owned baselines to establish valid requests, record caller,
scope, payload, API version, HTTP error, request IDs, and timestamps, and never
capture bearer tokens. A malformed request is not an authorization denial.
Stop on unexpected out-of-scope access, preserve evidence, and remove temporary
access with bootstrap authority. Issued credentials and sessions can outlive
trust or grant removal.

The [validation record](../../managed-byoc-v2/validation.md) preserves earlier
runtime lifecycle, escalation, and discarded-controller results. None proves
the revised native design. Local mocked tests verify fixture scope and DNS
permissions plus the Deployment caller requirement; they do not authenticate
to Azure or prove effective authorization.
