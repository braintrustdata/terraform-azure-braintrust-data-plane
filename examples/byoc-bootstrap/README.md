# Deployment bootstrap sandbox example

**Experimental design preview.** An isolated Azure apply and the small runtime-IAM
lifecycle passed December 9; protected-IAM/escalation and credential-lifecycle
acceptance remain open. See the [validation record](../../managed-byoc-v2/validation.md).
Review the [Deployment contract](../../managed-byoc-v2/deployment.md)
before provisioning. The bootstrap requires Azure resource authority, not
corporate-directory Global Reader.

Use Terraform **1.17.2** (`tfenv install 1.17.2` if needed); the local
`.terraform-version` selects it in this directory. AzureRM is pinned to **5.16.0**.
Commit/review the example's dependency lock file when updating its provider.

## Prepare

Use a dedicated sandbox subscription, an Azure bootstrap administrator, a chosen
region, and an existing dedicated AWS source role/outbound issuer. Register
`Microsoft.ManagedIdentity` and `Microsoft.Storage` as the sandbox administrator;
the example provider does not register providers. Azure workload/PIM licensing
and a second Entra tenant are not prerequisites for this machine fixture.

Set the required variables in an uncommitted `terraform.tfvars`:

```hcl
subscription_id            = "<sandbox-subscription-guid>"
binding_name               = "azure-iam-lab"
location                   = "eastus2"
aws_token_issuer           = "https://<account-issuer>.tokens.sts.global.api.aws"
aws_deployment_role_arn    = "arn:aws:iam::<source-account>:role/<dedicated-source-role>"
state_storage_account_name = "<globallyuniquestoragename>"
```

The two opt-ins default to false:

```hcl
enable_experimental_runtime_iam = true
create_boundary_fixtures        = true
```

Enable both only for the isolated runtime-IAM experiment. Without the first,
the bootstrap intentionally grants no runtime role authoring or assignment
management and the runtime-IAM fixture is expected not to apply successfully.
The protected fixtures are inert service principals/metadata-read roles, not
the actual human support implementation.

## Bootstrap administrator stage

Configure a separate customer-controlled backend before a real bootstrap apply.
Never migrate this configuration's state to its own deployment-state output.
Authenticate as the sandbox bootstrap administrator, review a saved plan, and
apply only after confirming the subscription and experimental permissions:

```bash
terraform init
terraform plan -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
terraform output -json deployment_identity
terraform output -json boundary_test_targets
```

Export the runtime fixture's non-secret input object into an ignored variable
file. Keep its state separate as well:

```bash
terraform output -json runtime_iam_fixture_inputs | jq '{bootstrap: .}' > ../byoc-runtime-iam-fixture/bootstrap.auto.tfvars.json
```

Next, switch authentication to Deployment and follow the
[runtime fixture instructions](../byoc-runtime-iam-fixture/README.md). A
successful bootstrap-admin apply is not evidence that Deployment can operate.

The state backend output is for the later workload configuration, which must
use Entra data-plane authorization (`use_azuread_auth = true`) rather than account
keys. The sandbox run proved state read/write and native lease collision/release;
renewal and recovery remain open. This example does not generate AWS JWTs or
implement the deployment broker.

## Retention and cleanup

After collecting evidence, destroy only the runtime fixture under its own state.
Protected sentinels and bootstrap resources remain customer/admin-owned. The
state account and container have Terraform `prevent_destroy` guards; ordinary
bootstrap destruction is intentionally blocked. Retire them only through a
reviewed state-recovery and retention procedure. There is no automatic teardown
script and no blanket resource-group deletion command in this example.
