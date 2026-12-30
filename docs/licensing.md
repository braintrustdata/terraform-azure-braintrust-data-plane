# Brainstore and Loop licensing

Brainstore and Loop worker telemetry use the same Braintrust license. There is
no additional Loop license input. Choose one owner for the application-vault
license secret before deploying infrastructure.

## Customer-owned secret

For managed BYOC, populate a secret in a customer-owned application Key Vault
before the first infrastructure apply. Pass references only.

```hcl
module "braintrust" {
  source = "<pinned module source>"
  # Other infrastructure inputs and providers omitted.
  key_vault_id = "/subscriptions/<subscription>/resourceGroups/<workload-group>/providers/Microsoft.KeyVault/vaults/<application-vault>"
  existing_brainstore_license_key_secret_name = "brainstore-license-key"
  brainstore_license_key_revision = "<non-secret version or rotation marker>"
  # Leave brainstore_license_key unset.
  # With Loop, link the zone before installation (see the default example).
  sandbox_vault_private_dns_zone_id = "<privatelink.vaultcore.azure.net ARM ID>"
}
```

Terraform creates no license secret in this mode, performs no license value
lookup, and does not delete the secret. Its non-secret `brainstore_license`
output identifies the binding. `application_key_vault.secret_names` supplies the
same secret name to application CSI. The Loop installer reads the value directly
in Azure using its secret-scoped read grant, before creating PKI or installing
workers. The vault must contain a valid value at that point.

This input supports a secret in the supplied application vault. Its name must differ from the module's other managed
application secrets. A separate license-only vault would also require application CSI changes. The private Loop
PKI vault remains dedicated to sandbox TLS.

## Module-managed secret

The existing sensitive `brainstore_license_key` input still creates
`brainstore-license-key`. The value is stored in Terraform state. The module
ignores subsequent value changes so an external update is preserved. Rotate the
value directly in Key Vault.

Loop installation requires a nonempty inline value in this mode. During worker
drain, a legacy empty input is accepted so removal can proceed without supplying
a license again. The installer rejects missing, blank and `pending-installer`
values before installation. With Loop disabled, the earlier empty-then-populate
workflow remains available, provided a real license is set before deploying the
application.

## Rotation

1. Write a new valid version of the same secret in Key Vault through the owning
   customer process. Keep values out of CLI arguments, source files and logs.
2. Set `brainstore_license_key_revision` to the new non-secret version or a new
   operation marker and apply infrastructure. This reruns the Loop installer.
3. The installer copies the resolved value into `sandbox-telemetry`. Its worker
   revision includes the resolved Key Vault version ID, so the existing worker
   controller drains and replaces workers safely. Repeating the same version
   keeps the revision stable. No license value is placed in Helm history.
4. Verify application CSI synchronization and roll application pods consuming
   the license through environment variables. Updating the synced Kubernetes
   Secret alone does not refresh running processes. The application deployment
   stage owns that rollout.

There is no automatic watcher for license changes. Callers must change the
revision or explicitly replace the installer-run resource and refresh application
consumers. A rotation racing an installation should be serialized by the caller.
See the [bootstrap contract](bootstrap-contract.md) for managed orchestration.

The first upgrade from a TLS-only worker revision changes that revision once,
even if the license is unchanged. Allow a controlled worker drain and replacement
when adopting this module version. Later reruns with the same TLS and license
version keep the revision stable.

## Existing-state migration

The module-managed secret moves automatically from
`azurerm_key_vault_secret.brainstore_license_key` to
`azurerm_key_vault_secret.brainstore_license_key[0]` through a `moved` block.
Keep the module path unchanged and review the plan to confirm there is no
license replacement.

Only use the following secret handoff if the deployment **already uses a
caller-supplied vault**. If the module created the vault, keep that configuration.
Setting `key_vault_id` to its ID would remove the managed vault and networking
from the configuration. Detaching the license secret alone would leave the vault
itself planned for deletion.

To transfer the secret in a caller-supplied vault, keep `key_vault_id`
unchanged. Back up state securely and confirm the vault and value. Remove only
this secret's Terraform state entry without deleting the remote secret. Then
select the existing-secret path and review the plan.
Use the address actually present in state, including the module path and `[0]`
after migration. Never apply a plan that destroys the retained secret. Keep old
state versions protected because an earlier inline value can remain in history.
An existing vault alone does not imply external ownership of the license.
