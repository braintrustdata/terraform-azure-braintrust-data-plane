# Directory integration example

**Historical example. Do not apply.** This two-package example predates
[sign-in-only enrollment and native PIM](../../managed-byoc-v2/directory-integration.md).
It lacks the temporary Enroll package and uses a different application
contract. Do not grant delegated PIM scheduling permission for this design.

**Earlier configuration.** The customer identity team owns this root and its
state. Use a separate, durable remote backend outside Deployment's access,
with a distinct key from every regional bootstrap and workload. No backend
is selected here. See the [installation sequence](../../modules/byoc-directory-integration/README.md)
and [directory permissions](../../managed-byoc-v2/directory-integration.md#directory-permissions).

Both providers use the specified customer tenant and installer application.
Configure its credentials outside Terraform inputs, for example through the
providers' certificate environment settings. Verify both provider identities
before planning. The installer must be independent of the Braintrust apps.
No installation privileges or OAuth consent are granted automatically.

The installer needs authority to create and own groups, application registrations
and service principals, assign application access and manage entitlement and
PIM configuration. Review Graph permissions including `Group.ReadWrite.All`,
`Application.ReadWrite.All`, `AppRoleAssignment.ReadWrite.All`,
`EntitlementManagement.ReadWrite.All`, `RoleManagementPolicy.ReadWrite.AzureADGroup`
and `PrivilegedAccess-CustomExt.ReadWrite.All` with the directory administrator.
These are broad installation privileges. Minimum privileges for each phase
remain under review. Never grant them to the runtime applications.

```hcl
customer_tenant_id  = "<customer-tenant-guid>"
installer_client_id = "<customer-installer-client-guid>"
owner_object_ids    = ["<customer-custodian-object-guid>"]
phase               = "register"

braintrust = {
  tenant_id             = "<verified-publisher-tenant-guid>"
  assignments_client_id = "<assignment-application-client-guid>"
  activation_client_id  = "<interactive-application-client-guid>"
  callback_host         = "support.example.invalid"
}

activation = {
  mode   = "braintrust"
  notify = ["identity-team@example.invalid"]
}
```

Replace the placeholders using independently verified registration details.
Use only the reviewed hostname, without a protocol or path. The module builds
the preapproval URL and adds a postapproval URL in customer approval mode.
Both modes apply only to Diagnostics. Observer is standing read access.
To require customer approval for Diagnostics, choose this configuration
before registration.

```hcl
activation = {
  mode              = "customer"
  approver_group_id = "<customer-approver-group-guid>"
  notify            = ["identity-team@example.invalid"]
}
```

Use a customer-controlled approver group separate from both support groups.
Confirm it has independent active approvers. Braintrust hosts the callback
in both modes.

## Review the installation

1. Start with `register`. Review `registration` and manually link the required
   extensions on the Diagnostics **Member** policy in the Entra portal.
2. Change only `phase` to `integrate`. Verify that Diagnostics delivers
   **Eligible Member** and the package has no existing assignments.
3. Advance to `delegate` after reviewing the catalog and application grants.
   App assignment alone does not provide consent.
4. Use the [module handoff](../../modules/byoc-directory-integration/README.md#outputs-and-maintenance)
   to share `registration` and `support_configuration` with Braintrust. Pass
   the complete `regional_support` output to the subscription administrator.
   Test the controls before enabling workload access.

For a syntax and provider check without installing any directory objects,
run `terraform init -backend=false` followed by `terraform validate` in this
example. These checks do not establish effective permissions.
