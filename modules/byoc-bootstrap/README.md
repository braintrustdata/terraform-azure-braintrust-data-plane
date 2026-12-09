# Experimental managed BYOC bootstrap

**Design preview; sandbox only. Runtime IAM delegation failed live security qualification.** Start with the
[architecture overview](../../managed-byoc-v2/README.md) and
[Deployment contract](../../managed-byoc-v2/deployment.md).

This module establishes a dedicated Deployment managed identity and exact AWS
federation trust, separate protected/workload resource groups, a deployment-state
account/container, and scoped assignments. It is not called by the existing
data-plane module and changes no existing deployment by itself.

## Usage and ownership

Use [the complete example](../../examples/byoc-bootstrap/README.md). The caller
configures an AzureRM provider with the sandbox subscription. Customer/bootstrap
authority must be able to create the two resource groups, managed identity,
federation credential, storage resources, and scoped role definitions/assignments.
Register `Microsoft.ManagedIdentity` and `Microsoft.Storage` independently; the
example disables automatic provider registration. Directory Global Reader is
neither required for this module nor sufficient to apply it.

Bootstrap state belongs in a separate customer-controlled backend. The account
created here is for later workload state only. Keep bootstrap state and any
saved plans outside the workload backend, repository, and ordinary support access.

Required inputs: `binding_name`, `location`, `aws_token_issuer`,
`aws_deployment_role_arn`, and `state_storage_account_name`. The binding produces
stable role/assignment GUIDs; changing it is not a rename operation. Outputs
describe Deployment identity/trust, scopes, backend settings, and test targets.
No customer secret or token is accepted or returned.

The AWS issuer must be obtained from outbound federation for the source account,
not constructed from an account ID. The exact IAM role ARN is the `sub`; request
AWS tokens with `AWSIdentity` subject mode and RS256 signing. AWS token issuance,
Entra exchange and Terraform/backend credential renewal are separate integration
work. The December 9 sandbox run proved direct AWS-to-Entra exchange and
Terraform OIDC backend/provider authentication; wrong source role and audience
were rejected. Manual renewal, expired-assertion rejection, trust removal, and
grant cutoff were tested. Full Azure-token expiry and automatic renewal remain
untested. Runtime IAM create/update/refresh/no-change/removal passed, but a later
sandbox test demonstrated workload-scope escalation through an editable role.
Temporary AWS roles were removed and the original disabled federation setting
restored. See the
[validation record](../../managed-byoc-v2/validation.md) for scope and retention.

## Provisional permissions

- Contributor on the workload group is the initial infrastructure baseline
- Storage Blob Data Contributor is scoped to the state container
- Runtime IAM authoring/delegation is off unless
  `enable_experimental_runtime_iam = true`
- Experimental delegation also requires reviewed role GUIDs in
  `runtime_role_definition_ids`. Its condition excludes users/groups and the
  Deployment principal, plus any additional `protected_principal_ids`
- Permission JSON lives in `roles/` and is consumed by Terraform. It describes
  custom permission blocks, not complete standalone CLI role documents

**An editable custom role can provide an alternate grant path.** Assignment
conditions do not constrain its permission contents. The experimental opt-in is
for testing that gap, not an assertion that the gap is closed. Do not apply it to
a shared or production subscription. See the contract's escalation acceptance gate.

The state endpoint is a public HTTPS endpoint with Entra authorization in this
first connectivity profile; private endpoints/firewall rules are not implemented.
Versioning and 30-day soft deletion aid recovery, but grants still permit state
blob modification/deletion. `prevent_destroy` blocks ordinary Terraform removal
of the state account/container while this configuration remains present. It is
not a cloud-side deny or an immutability guarantee. Retirement requires explicit
customer review and recovery/retention handling; do not delete either group to
clean up a fixture.

## Local checks

From the repository root:

```bash
TFENV_TERRAFORM_VERSION=1.17.2 bash scripts/validate-byoc-bootstrap.sh
```

This initializes providers without a backend and runs formatting, validation,
and mock tests. It makes no Azure changes and supplies no live IAM evidence.
The bootstrap validation target is Terraform **1.17.2** (one patch behind
1.17.3) and AzureRM **5.16.0** (latest stable provider verified December 9, 2026).
The module and examples pin that provider exactly. Scoped `.terraform-version`
files support tfenv; the CI step selects the same CLI without upgrading the
data-plane module's toolchain. The runnable examples commit provider lock files;
review version/checksum changes explicitly rather than tracking a floating latest.
AzureRM 5 is a major-version upgrade from the original experiment's 4.81 baseline.
This standalone bootstrap is validated separately from the data-plane root.

No Observer/Diagnostics profiles, Support Activation identity, PIM scheduling,
Entra directory integration, Azure Policy guardrails, or operation audit sinks
are implemented by this module yet.
