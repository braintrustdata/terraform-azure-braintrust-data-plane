# Terraform and AzureRM compatibility

| Component | Supported requirement | Repository qualification selection |
| --- | --- | --- |
| Terraform CLI | `>= 1.10.0` | `1.10.0` minimum and `1.17.3` development/CI |
| AzureRM | `>= 4.81.0, < 5.0.0` | `4.81.0` |
| Random | Existing module requirements unchanged | `3.9.1` |

The root, child modules, and default example declare consistent Terraform/AzureRM
requirements. The AzureRM floor is the baseline being qualified for the module's
2.0.0 release, rather than a claim that every existing resource first appeared in
4.81.0. The previously advertised 4.27.0 fails current-module validation with seven
schema errors in the Key Vault RBAC and federated-identity configuration. AzureRM 4.81.0 includes `azurerm_managed_redis`; replacement Redis service
configuration and migration are separate work. AzureRM 5.x is outside this release's
qualified range and requires its own migration review.

## Reproducible development and CI

`mise install` installs Terraform 1.17.3. CI also runs with Terraform 1.10.0 and runs
on pull requests and pushes to `main` and `v2`.

The repository checks in provider lock files for the module root, AKS test root,
and default example. They select AzureRM 4.81.0 and, where used, Random 3.9.1,
with checksums for Linux AMD64 and macOS ARM64. CI initializes with
`-lockfile=readonly`; provider upgrades must be reviewed changes to those locks.

```sh
mise run lint
mise run validate
mise run test
```

The same mocked test runner is introduced by the AKS authentication work (#43).
Before that work lands, an empty test suite is not evidence of AKS behavior.

## Upgrading an existing deployment

1. Use Terraform 1.10.0 or newer. The previous root requirement said 1.9.0 even
   though the child modules already required 1.10.0.
2. In your own root configuration, allow AzureRM 4.81.0 within 4.x. Review its
   release notes from your currently selected provider before upgrading.
3. Run `terraform init -upgrade`, review the provider selections/checksums in
   your root's `.terraform.lock.hcl`, and commit that file in your deployment repo.
4. Run and review `terraform plan` before applying. Investigate any replacement,
   destruction, or unexpected resource change; the dependency baseline change
   does not intentionally change resource configuration or addresses.

A reusable module's lock file does not set the provider version in a consuming
configuration. Customers control provider selection through their root constraints
and lock file. Raising the minimum rejects older providers; it does not silently
upgrade an already locked deployment.

## Qualification

Static qualification passed with Terraform 1.10.0 and 1.17.3, AzureRM 4.81.0,
and Random 3.9.1: formatting, TFLint, and root/default-example/AKS validation.
An isolated integration of #43, #45, and #46 also passed all 12 mocked tests on
both Terraform versions. The baseline PR alone has no runtime tests until the
AKS authentication/permissions tests land.

Live fresh-deployment, upgrade, and cleanup qualification is in progress. A
successful static check does not establish live Azure lifecycle compatibility.
