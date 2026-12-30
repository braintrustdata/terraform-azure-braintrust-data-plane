# Directory integration example

**Design preview.** Review the [access model](../../managed-byoc-v2/directory-integration.md)
with your identity and security teams. This example requires verified
publisher applications and an operational Braintrust incident service before
use with engineers. Deployment alone requires no directory installation.

## Before you start

The customer identity team owns this root and its state. Use a separate, durable remote backend outside Deployment's access,
with a distinct key from every regional bootstrap and workload. No backend
is selected here. See the [installation sequence](../../modules/byoc-directory-integration/README.md)
and [directory permissions](../../managed-byoc-v2/directory-integration.md#directory-permissions).

Both providers use the specified customer tenant and installer application.
Configure its credentials outside Terraform inputs, for example through the
providers' certificate environment settings. Verify both provider identities
before planning. The installer must be independent of the Braintrust apps.
The example grants no installer privileges. The module explicitly manages the
reviewed enrollment application’s sign-in-only consent.

## Installer permissions

Review these Microsoft Graph application permissions with your directory
administrator. They apply across the directory and can affect other
applications. The example does not grant them. Use a dedicated installer,
record its original authority and remove temporary credentials and grants
after maintenance. Never assign installer privileges to runtime applications.

| Installer permission | Purpose |
| --- | --- |
| `Group.ReadWrite.All` | Create and manage the support groups |
| `User.Read.All` | Resolve user owners with the pinned AzureAD provider |
| `Application.ReadWrite.All` | Manage the callback app and local enterprise applications |
| `DelegatedPermissionGrant.ReadWrite.All` | Manage [delegated consent](https://learn.microsoft.com/en-us/graph/api/oauth2permissiongrant-post?view=graph-rest-1.0) for enrollment |
| `EntitlementManagement.ReadWrite.All` | Configure the catalog, packages, assignment policies and catalog delegation |
| `RoleManagementPolicy.ReadWrite.AzureADGroup` | Configure the Diagnostics group Member policy |
| `PrivilegedAccess-CustomExt.ReadWrite.All` | Register the incident checks |

These permissions were used together in an assisted installation. Minimum privileges for
individual phases remain under review. The enrollment application receives
only `openid` and `profile` consent and requires assignment. It cannot
request PIM activation on behalf of an engineer through these scopes.

## Directory inputs

If the publisher already has a connected organization in this directory,
set `existing_connected_organization_id` to its independently verified ID.
It must be proposed with exactly that publisher tenant as its identity source.
The module reads the existing object and leaves its ownership and settings
unchanged. A new state key cannot create a second partner for the same source.

```hcl
customer_tenant_id  = "<customer-tenant-guid>"
installer_client_id = "<customer-installer-client-guid>"
owner_object_ids    = ["<customer-custodian-object-guid>"]
phase               = "register"

braintrust = {
  tenant_id             = "<verified-publisher-tenant-guid>"
  assignments_client_id = "<assignment-application-client-guid>"
  enrollment_client_id  = "<enrollment-application-client-guid>"
  enrollment_role_id    = "<enroll-role-guid>"
  callback_host         = "support.example.invalid"
}

activation = {
  mode   = "braintrust"
  notify = ["identity-team@example.invalid"]
}
```

Use lowercase GUIDs and independently verified registration details.
Obtain the publisher tenant, both client IDs, the Enroll application role ID
and callback hostname from Braintrust. Keep populated values private.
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

Review a fresh plan at each phase using the same backend and key. For
existing configurations, read [migration guidance](../../modules/byoc-directory-integration/README.md#existing-installations)
first. Never switch phases backward to suspend access.

1. Start with `register`. Review `registration` and manually link the required
   extensions on the Diagnostics **Member** policy in Entra. Select **Enabled**
   for preapproval. In customer mode also verify the independent approver group
   and postapproval check. Leave the Owner policy and tenant defaults alone.
2. Change only `phase` to `integrate`. Confirm the two-hour activation limit,
   MFA, ticket and justification. Verify that Diagnostics delivers only
   **Eligible Member**, with no active membership or engineer assignments.
3. Advance to `delegate` after checking the entire catalog, the three sole
   grants, assignment policies and consent. The assignment manager can
   assign every package in this catalog. Keep unrelated packages out.
4. Review `registration` and `support_configuration` before sharing them with
   Braintrust through an authenticated channel. Pass only the complete
   `regional_support` value to each [regional administrator](../byoc-bootstrap/README.md#directory-managed-support).
   Confirm a no-change plan and verify removal of temporary installer access.

If a write is interrupted, [reconcile the result](../../modules/byoc-directory-integration/README.md#recover-an-uncertain-enroll-association)
before retrying. Native PIM activation needs no delegated scheduling consent.

For a syntax and provider check without installing any directory objects,
run `terraform init -backend=false` followed by `terraform validate` in this
example. These checks do not establish effective permissions.
