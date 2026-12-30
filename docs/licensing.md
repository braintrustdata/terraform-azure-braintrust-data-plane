# Brainstore and Loop licensing

Brainstore and Loop worker telemetry share one license. Choose one source.

## Existing secret

Populate the secret in an existing RBAC-enabled application Key Vault before
applying Terraform. Omit `brainstore_license_key` and pass these module inputs.

```hcl
key_vault_id                                = "<application vault ARM ID>"
existing_brainstore_license_key_secret_name = "brainstore-license-key"
# Required with Loop and an existing application vault
sandbox_vault_private_dns_zone_id           = "<Key Vault private DNS zone ARM ID>"
```

Terraform neither manages this secret nor reads its value into state. The Loop
installer reads it directly. The Terraform caller still needs access to manage
other secrets and encryption keys. See [Key Vault networking](key-vault-networking.md).

## Module-managed secret

Set the sensitive `brainstore_license_key` input. Terraform creates
`brainstore-license-key` and stores the initial value in state, even if you
supply `key_vault_id`. Later input changes are ignored. Loop installation
requires a nonempty value. An empty string is allowed during drain or with
Loop disabled. Populate the secret before starting the application.

## Rotation

1. Write a new version of the same secret in Key Vault. Rotation is manual.
2. Change `brainstore_license_key_revision` to a new non-secret marker and
   apply Terraform. The Loop installer reads the latest version and rolls
   workers when the resolved version changes. The marker does not pin a version.
3. Verify CSI has synchronized the new value, then restart application pods
   that read the license through environment variables.

## Existing deployments

The `moved` block transfers the managed secret to
`azurerm_key_vault_secret.brainstore_license_key[0]` automatically. Verify the
plan preserves it. The first upgrade to license-aware worker revisions causes
one controlled worker rollout even if the license is unchanged.

**Keep the current vault configuration.** Setting `key_vault_id` for a
module-created vault can plan deletion of the vault and its networking.

Only transfer secret ownership if you already supply the vault. Back up state
securely and verify the live secret. Remove only the license entry from state
using its exact address, including the module path and index if present. Switch
to the existing-secret inputs and review the plan. Never apply a plan that
deletes the retained secret or vault. Protect older state versions containing
the license.
