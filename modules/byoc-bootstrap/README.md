# Experimental managed BYOC bootstrap

**Design preview; sandbox only. The failed direct-delegation mode was removed; the split-authority mode passed the tested sandbox paths but is not customer-qualified.** Start with the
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
- Runtime IAM is off by default. The failed direct-assignment mode and its
  fixed role-ID list have been removed from the module
- Sandbox-only `enable_dynamic_runtime_iam` gives Deployment role authoring
  behind a workload-group Azure Policy, but gives assignment authority to a
  separately federated identity in the protected bootstrap group. It requires
  `aws_assignment_controller_role_arn` and the trusted
  [controller script](../../scripts/runtime-assignment-controller.py)
- The controller assignment has an ABAC condition excluding protected and human
  principals. Its code checks role contents, policy, scope, and recipient before
  granting a dynamic role ID. Those code and credential boundaries remain
  security critical; no hosted controller is supplied
- Permission JSON lives in `roles/` and is consumed by Terraform. It describes
  custom permission blocks, not complete standalone CLI role documents

**The controller identity is privileged.** Its ABAC condition excludes
protected/human recipients, but cannot inspect the role being assigned. The
separate controller code and credential isolation are part of the boundary.
The sandbox opt-in is not approved for shared or production subscriptions.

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
Terraform mock tests, and focused controller security tests. It makes no Azure changes and supplies no live IAM evidence.
The bootstrap validation target is Terraform **1.17.2** (one patch behind
1.17.3) and AzureRM **5.16.0** (latest stable provider verified December 9, 2026).
The module and examples pin that provider exactly. Scoped `.terraform-version`
files support tfenv; the CI step selects the same CLI without upgrading the
data-plane module's toolchain. The runnable examples commit provider lock files;
review version/checksum changes explicitly rather than tracking a floating latest.
AzureRM 5 is a major-version upgrade from the original experiment's 4.81 baseline.
This standalone bootstrap is validated separately from the data-plane root.

No actual Observer/Diagnostics profiles, Support Activation identity, PIM
scheduling, Entra directory integration, hosted controller, or operation audit
sink is implemented. The dynamic-mode Azure Policy is a narrow sandbox guardrail
against Authorization and wildcard actions in workload runtime roles, not a full
permission ceiling. See the [live split-authority record](../../managed-byoc-v2/dynamic-runtime-iam.md).
