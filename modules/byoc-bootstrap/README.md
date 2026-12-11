# Regional managed BYOC bootstrap

**Functional preview; workload IAM tradeoff accepted for the MVP.** The completed
Deployment-only sandbox pass confirmed additional IAM authority inside an enrolled
group and denied the tested protected-scope paths. See the [accepted decision and
Microsoft warning](../../managed-byoc-v2/security-gate.md#accepted-mvp-workload-iam-tradeoff).
The customer enrolls workload resource groups in a regional bootstrap. Deployment
manages runtime IAM inside those groups, with no general permission ceiling
there. There is no assignment controller or customer runtime-IAM pipeline. The
native permission package remains opt-in. Customer approval, human access, and
remaining credential-lifecycle qualifications are separate.

## Resources and inputs

Bootstrap creates a separate protected group, Deployment managed identity and
exact AWS federation, one regional state/evidence storage account, independent
state and operation-evidence containers per plane, and scoped grants. Its own
Terraform state must live in a different customer-controlled backend outside
Deployment access. The initial default key preserves the original single-plane
group name, state container, backend key, and grant IDs through moved blocks.

Required inputs are `binding_name`, `location`, `aws_token_issuer`,
`aws_deployment_role_arn`, and `state_storage_account_name`. Use a distinct binding
per region. Supply `workload_resource_groups` as a map keyed by stable data-plane
ID; each value accepts `name` and `create` (default true). Existing groups require
`create=false` and their name. Duplicate groups and bootstrap-group enrollment
are rejected. With no map supplied, the legacy `default` plane is retained.

```hcl
workload_resource_groups = {
  default = {}
  staging = { name = "customer-braintrust-staging", create = false }
}
enable_deployment_permissions = true # isolated functional preview only
```

Customer bootstrap updates enroll additional groups. Runtime roles remain
dynamic; there is no expected runtime-role ID allowlist. The `workloads` output
contains each group's ID/name, state backend, and evidence destination. Singular
scope/backend outputs are legacy aliases for the `default` key and are null
when that key is absent. Inputs and outputs contain no credentials.

## Native Deployment grants

Always installed: Contributor at each enrolled workload group; Blob Data
Contributor at each designated state container; and a custom evidence-writer
grant at each operation container. Evidence grants allow blob write/add, with
no blob read/delete grant. They can still overwrite records; this is not WORM.

`enable_deployment_permissions` additionally installs:

- Custom role-definition authoring and conditioned role-assignment management,
  assigned at each workload group. Their definitions include protected bootstrap
  assignable scope. Conditions restrict direct recipients to service principals,
  exclude Deployment/additional protected IDs, and block known privileged and
  bootstrap delegation role IDs. This is not a transitive ceiling.
- Workload-group Blob Data Contributor, Key Vault Crypto Officer, Key Vault
  Secrets Officer, and AKS RBAC Cluster Admin for the normal Terraform/Helm path.
- Native role-content Policy that blocks Authorization permissions and wildcard
  provider namespaces while allowing provider-specific wildcards. This is a
  limited guardrail, not a complete classification of escalation paths.

No infrastructure or runtime IAM grant is assigned at subscription scope. The
role definitions themselves are subscription resources; their grant scopes are
the enrolled groups. Policy is currently assigned at those groups. Effective
workload authority, Policy tampering, protected definitions/grants, and shared
subscription containment still require further security tests.

## State, retention, and retirement

Storage uses Entra authorization, disabled shared keys, versioning, and 30-day
blob/container soft deletion. The current network profile is a public HTTPS
endpoint. Deployment deliberately writes/deletes its workload state; it cannot
be described as immutable. It writes structured evidence through the
[executor](../../scripts/deployment_executor.py); unique event names and
conditional creation do not prevent another authorized writer from overwriting.

Managed workload groups and state/evidence resources use `prevent_destroy`.
Removing a map entry intentionally fails while retained resources remain owned
by this configuration. Retirement is an administrator operation: destroy/retain
the data plane deliberately, preserve required backend/evidence history, review
the resources to retain outside Terraform ownership, then remove enrollment and
review the resulting grant removals. Do not delete the bootstrap group, move
bootstrap state into a workload container, or use blanket group deletion.
Switching a managed group to `create=false` also requires explicit state/ownership
handoff rather than an ordinary variable change.

## Verification

Use the [example](../../examples/byoc-bootstrap/README.md) and
[functional qualification record](../../managed-byoc-v2/functional-qualification.md).
Run `TFENV_TERRAFORM_VERSION=1.17.2 bash scripts/validate-byoc-bootstrap.sh` for
formatting, schema validation, Terraform configuration tests, and executor tests.
Mock checks make no Azure authorization claims. Bootstrap pins AzureRM 5.16.0;
the integrated infrastructure example separately pins AzureRM 4.81.0.
