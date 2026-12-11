# Terraform and AzureRM compatibility

| Component | Supported requirement | Repository qualification selection |
| --- | --- | --- |
| Terraform CLI | `>= 1.10.0` | `1.10.0` minimum and `1.17.3` development/CI |
| AzureRM | `>= 5.15.0, < 6.0.0` | `5.15.0` |
| Random | Existing module requirements unchanged | `3.9.1` |

The root, child modules, and default example use consistent requirements. AzureRM
5.15.0 is the selected previous minor release series for the module's planned
2.0.0 release. The checked-in provider locks make CI/example selections explicit;
consuming deployments retain their own root constraints and lockfiles.

## AzureRM 5 compatibility changes

- Private DNS VNet links reference `private_dns_zone_id` instead of the removed
  resource-group/name arguments. Resource addresses and DNS-link names are preserved.
- Storage uses the supported `public_network_access = "Enabled"` argument, retaining
  the earlier `public_network_access_enabled = true` setting.
- AKS declares `node_provisioning_profile { mode = "Manual" }`, retaining the module's
  Terraform-managed node pools under the newly required provider schema.
- AzureRM 5 defaults to no automatic resource-provider registration. The default
  example explicitly lists the service namespaces used by the module, including
  AKS monitoring prerequisites and optional Front Door.
- The example enables location/resource-provider validation in
  `features.enhanced_validation` to preserve the earlier plan-time checks. It does
  not enable the separate preflight API feature.

The current Key Vault RBAC, workload federation, storage-account IDs and TLS
settings already use the supported forms. Replacing Azure Cache for Redis remains
separate work; this dependency update does not migrate cache services or data.

### Service registration and scoped deployment identities

The explicit registration list is in [the default provider configuration](../examples/default/provider.tf).
Subscription-level registration requires appropriate administrator permissions.
An administrator can pre-register the required namespaces; deployments scoped to
a resource group can then use `resource_provider_registrations = "none"` and
`resource_providers_to_register = []`. This module does not grant subscription
registration permissions. Register only the namespaces needed for your selected
components; the example includes the optional Front Door namespace.

## Reproducible development and CI

`mise install` installs Terraform 1.17.3. CI also tests Terraform 1.10.0 and runs
on pull requests and pushes to `main` and `v2`.

Provider lock files for the root, AKS test root, and default example select AzureRM
5.15.0 and, where used, Random 3.9.1, with checksums for Linux AMD64 and macOS ARM64.
CI initializes with `-lockfile=readonly`; provider upgrades require reviewed lock
changes.

```sh
mise run lint
mise run validate
mise run test
```

The shared mocked test task is also introduced by AKS authentication PR #43. The
baseline branch alone has no mocked cases until those AKS test suites land.

## Upgrading an existing deployment from AzureRM 4.x

1. Use Terraform 1.10.0 or newer. The old root advertised 1.9.0 even though child
   modules already required 1.10.0.
2. Upgrade the module configuration and root provider requirements together so
   both allow AzureRM 5.15.0 within 5.x. The new DNS-link schema requires 5.x.
3. Review provider registration and validation settings using the example above.
4. Run `terraform init -upgrade`, review the provider versions/checksums in your
   root `.terraform.lock.hcl`, and commit the lockfile in your deployment repo.
5. Review `terraform plan` before applying, including any AKS profile change,
   replacement, destruction, or unexpected resource change. Preserve existing
   resource addresses and names; do not discard state to bypass an upgrade error.

A reusable module's lock file does not control provider selection in a consuming
configuration. Customers control that through their root constraints and lockfile.

## Current AzureRM 5 qualification

Root/default-example/AKS validation passed on Terraform 1.10.0 and 1.17.3 with
AzureRM 5.15.0. Combined AKS mock tests, latest-head CI, a live 4.81.0-to-5.15.0
upgrade, fresh creation and teardown qualification are in progress. The earlier
4.x results below do not establish 5.x lifecycle compatibility.

## Upstream references

- [AzureRM 5 upgrade guide](https://github.com/hashicorp/terraform-provider-azurerm/blob/v5.15.0/website/docs/guides/5.0-upgrade-guide.html.markdown)
- [AzureRM 5.15.0 release notes](https://github.com/hashicorp/terraform-provider-azurerm/releases/tag/v5.15.0)
- [AKS monitoring registration prerequisites](https://learn.microsoft.com/azure/azure-monitor/containers/kubernetes-monitoring-enable#prerequisites)
- [Terraform 1.17.3 release notes](https://github.com/hashicorp/terraform/releases/tag/v1.17.3)
- [Dependency lock files](https://developer.hashicorp.com/terraform/language/files/dependency-lock)

## Earlier 4.x qualification — December 11, 2026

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
