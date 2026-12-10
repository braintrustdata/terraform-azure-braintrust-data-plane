# Experimental managed BYOC bootstrap

**Design preview; sandbox only.** This is the retained baseline bootstrap.
The assignment-controller experiment and its runtime-IAM/Policy wiring have
been removed. The [native Azure proposal](../../managed-byoc-v2/dynamic-runtime-iam.md)
keeps dynamic runtime IAM in Braintrust's deployment workflow; its remaining
workload authority requires assessment before new runtime grants are installed.
Customer-managed runtime IAM is outside this MVP.

This module creates separate bootstrap and workload resource groups, a dedicated
Deployment managed identity with exact AWS federation, a workload-state account
and container, workload Contributor, and container-scoped Storage Blob Data
Contributor. It is not called by the existing data-plane root.

## Usage and ownership

Use [the complete example](../../examples/byoc-bootstrap/README.md). Bootstrap
authority creates both groups, Deployment identity/trust, state resources, and
its grants. The workload group is the destination for the later data plane and
AKS. Register `Microsoft.ManagedIdentity` and `Microsoft.Storage` independently;
the example disables automatic provider registration. Directory Global Reader
is neither required for this module nor sufficient to apply it.

Required inputs are `binding_name`, `location`, `aws_token_issuer`,
`aws_deployment_role_arn`, and `state_storage_account_name`. The binding produces
stable assignment GUIDs; changing it is not a rename operation. Outputs describe
identity/trust, scopes, backend settings, and the installed Deployment grants.
No secret or assertion is accepted or returned.

Bootstrap state belongs in a separate customer-controlled backend, outside the
workload backend and Deployment's access. The created container is for later
workload state only. Deployment can write and delete those workload state blobs;
they are not immutable. Shared storage keys are disabled; versioning and 30-day
soft deletion support recovery. `prevent_destroy` guards the state account and
container in this configuration, not arbitrary Azure deletion. A public HTTPS
state endpoint is the current connectivity profile; private endpoints and
firewall rules are not implemented here.

## Current permissions and removed experiment

- Contributor is assigned only at the workload group. It is a broad starting
  point and can expose workload data or credentials through management APIs.
- Storage Blob Data Contributor is assigned only at the workload state container.
- No runtime custom-role authoring, role-assignment management, separate
  assignment identity, or role-content Policy is installed by this baseline.
  The [runtime fixture](../../examples/byoc-runtime-iam-fixture/README.md) therefore
  cannot currently complete under these grants.
- `enable_dynamic_runtime_iam`, `aws_assignment_controller_role_arn`,
  `protected_principal_ids`, and controller/delegation outputs were removed.
  Delete those obsolete inputs from experimental callers. They were not a
  supported customer interface. Older `enable_experimental_runtime_iam` and
  fixed runtime role-ID inputs also remain removed.

Temporary experiment resources were retired before this source removal. For
any separately retained experimental state, inspect and retire its resources
using the matching historical configuration and a reviewed plan first. Removing
source alone is not evidence of cloud cleanup. Do not delete either group or
move bootstrap state into the workload backend to retire the experiment.

## Evidence and local checks

The December 9 sandbox established exact AWS-to-Entra exchange, OIDC backend and
provider access, state locking/isolation, and a small runtime lifecycle under
earlier temporary grants. The direct-delegation model failed an escalation test;
the controller results do not qualify the replacement native proposal. Manual
renewal, expired assertions, trust removal, and grant cutoff were measured.
Full Azure-token expiry and automatic renewal remain open. See the
[validation record](../../managed-byoc-v2/validation.md).

From the repository root:

```bash
TFENV_TERRAFORM_VERSION=1.17.2 bash scripts/validate-byoc-bootstrap.sh
```

This runs formatting, schema validation, and Terraform mock tests without cloud
credentials. It provides no live authorization evidence. The bootstrap and
examples target Terraform 1.17.2 and pin AzureRM 5.16.0; review the examples'
provider lock files when changing versions. The existing data-plane root has a
separate compatibility task.
