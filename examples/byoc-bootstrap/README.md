# Deployment bootstrap sandbox example

**Experimental design preview.** This example installs baseline infrastructure
and state access. The assignment-controller experiment was removed. The
[native Azure proposal](../../managed-byoc-v2/dynamic-runtime-iam.md) still requires
assessment and new runtime IAM grants before a Deployment runtime-IAM apply.
It does not introduce customer-managed runtime IAM into the MVP.

Use Terraform 1.17.2 and AzureRM 5.16.0, selected by the local version and lock
files. Bootstrap requires Azure resource authority; corporate-directory Global
Reader is insufficient.

## Prepare

Use a dedicated sandbox subscription, bootstrap administrator, chosen region,
and dedicated AWS source role/outbound issuer. Register `Microsoft.ManagedIdentity`
and `Microsoft.Storage` as the administrator; this provider does not register
providers. Workforce/PIM licensing is not a prerequisite for this machine fixture.

Set the required values in an uncommitted `terraform.tfvars`:

```hcl
subscription_id            = "<sandbox-subscription-guid>"
binding_name               = "azure-iam-lab"
location                   = "eastus2"
aws_token_issuer           = "https://<account-issuer>.tokens.sts.global.api.aws"
aws_deployment_role_arn    = "arn:aws:iam::<source-account>:role/<dedicated-source-role>"
state_storage_account_name = "<globallyuniquestoragename>"
create_boundary_fixtures   = true
```

The optional protected fixtures are inert service-principal sentinels, not human
Observer, Diagnostics, or Support Activation profiles. Runtime delegation flags
and the separate controller AWS role input no longer exist.

## Bootstrap administrator stage

Configure a separate customer-controlled backend before a real bootstrap apply.
Authenticate as the sandbox administrator and review the plan for the exact
subscription and baseline grants:

```bash
terraform init
terraform plan -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
terraform output -json deployment_identity
terraform output -json boundary_test_targets
```

Bootstrap creates the workload group for the later data plane and AKS. Its state
must stay outside the workload backend. The workload backend requires Entra
data-plane authorization, not account keys.

The `runtime_iam_fixture_inputs` output contains non-secret configuration for the
[native Terraform fixture](../byoc-runtime-iam-fixture/README.md). It conveys no
runtime IAM authority. Do not apply that fixture until the proposed native grants
have been reviewed, implemented, and installed in the isolated sandbox.
No assertion generation or automatic renewal is supplied by this example.

## Retention and cleanup

The earlier temporary runtime/controller/Policy resources and AWS source roles
were removed; protected baseline resources and inert sentinels were retained.
See the [validation record](../../managed-byoc-v2/validation.md). Removing source
does not retire resources in a different experimental state; reconcile those
using their matching historical configuration and a reviewed plan.

Destroy a runtime fixture only under its own state after reviewed cleanup. Do
not delete the bootstrap/workload groups to clean up a test. State resources
have `prevent_destroy` guards and require a separate retention/recovery procedure.
