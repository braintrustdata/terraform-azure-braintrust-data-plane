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

## Upstream references

- [Terraform 1.17.3 release notes](https://github.com/hashicorp/terraform/releases/tag/v1.17.3)
- [AzureRM 4.81.0 release notes](https://github.com/hashicorp/terraform-provider-azurerm/releases/tag/v4.81.0)
- [Managed Redis in AzureRM 4.81.0](https://github.com/hashicorp/terraform-provider-azurerm/blob/v4.81.0/website/docs/r/managed_redis.html.markdown)
- [Provider requirements and version selection](https://developer.hashicorp.com/terraform/language/providers/requirements)
- [Dependency lock files](https://developer.hashicorp.com/terraform/language/files/dependency-lock)

## Qualification

Qualification on December 11, 2026 used AzureRM 4.81.0 and Random 3.9.1 for the
new baseline. The integration source combines this change with #43 (AKS auth),
#45 (platform grants), and #46 (prerequisite ordering); those Terraform changes
merge cleanly. The tested code combines baseline `c9b6f54` with #43 at
`0560eb2`, #45 at `a9a68a0`, and #46 at `84e8bd1`. The version-only change does not alter resource addresses or
resource configuration.

| Check | Result |
| --- | --- |
| Terraform 1.10.0 and 1.17.3: formatting, TFLint, root/default-example/AKS validation | Passed |
| Existing mocked tests in the combined AKS source, on both CLI versions | 12 passed per version |
| CI with locked providers, on both CLI versions | Passed |
| Previously advertised AzureRM 4.27.0 against the existing module | Failed: seven Key Vault/federation schema errors |
| Live comparison deployment: Terraform 1.10.5 / AzureRM 4.80.0 | Completed after one PostgreSQL configuration recovery apply |
| Upgrade that deployment to Terraform 1.17.3 / AzureRM 4.81.0 | Plan: all 64 managed instances unchanged; no-change apply passed |
| Fresh deployment: Terraform 1.10.0 / AzureRM 4.81.0 | Completed after the same PostgreSQL configuration recovery apply |
| Steady-state plan after the fresh deployment/recovery | All 64 managed instances unchanged |
| Teardown and independent absence verification | Completed after PostgreSQL reset recovery; both states empty and all four fixture/AKS-managed resource groups absent |

Both initial create attempts failed setting `shared_preload_libraries` with
Azure's `ServerIsBusy` response after HA server creation. Each recovery plan
contained 63 unchanged instances and only that one missing configuration; its
recovery apply succeeded. The provider/CLI alignment does **not** resolve this
configuration lifecycle reliability issue. Its root cause and a supported fix
remain follow-up work; neither initial apply is a clean first-attempt success.
Initial destroy also failed resetting PostgreSQL configuration: `cron.database_name`
in the upgraded fixture, and `azure.extensions` plus `cron.database_name` in the
fresh fixture. Both recovery destroy runs succeeded. Activity Log timing shows one
failed reset overlapping private-endpoint deletion; that is an investigation
lead rather than proof of causation. No new sleeps, retry resources, or blanket
configuration serialization were added to this dependency change.

The disposable East US 2 profile used an existing fixture resource group/vault,
module-managed VNet, PostgreSQL with SameZone HA, Standard C0 Redis, Blob storage
with three containers, and a new AKS cluster. AKS used three system nodes and
zero-node user pools. Actual ARM settings confirmed managed Entra/Azure RBAC and
disabled local accounts. Both storage-extension installs followed the user pools
and completed without the earlier AKS operation-conflict retry.

Azure retains the two soft-deleted, purge-protected test vaults for their configured
seven-day retention period. No active fixture resource group or managed resource
remains. Raw state, plans, and credentials were not committed.

The fixtures used the sandbox administrator and a synthetic license. They do not
qualify the least-privilege Deployment identity, human support roles, application
secret mounts/Blob I/O, active Brainstore cache workloads, Front Door, Helm, or
other networking/sizing profiles. PostgreSQL extension activation after the
separately documented first restart was not tested.

The baseline PR alone has no mocked test cases until the AKS tests land; the
12-test results above are from the explicit combined integration.
