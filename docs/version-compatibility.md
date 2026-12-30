# Terraform and AzureRM compatibility

| Component | Supported requirement | Repository qualification selection |
| --- | --- | --- |
| Terraform CLI | `>= 1.10.0` | `1.10.0` minimum and `1.17.3` development/CI |
| AzureRM | `>= 5.15.0, < 6.0.0` | `5.15.0` |
| Random | Existing module requirements unchanged | `3.9.1` |

The root, child modules, and default example use consistent requirements. AzureRM
5.15.0 is the tested provider for the planned 2.0.0 module release. The repository
lockfiles pin the providers for CI and the example. Consuming deployments use
their own root constraints and lockfiles.

## Module release versioning

Version the module according to its public interface, infrastructure behavior, and
supported compatibility requirements:

- **Major:** Breaking changes, including removing a top-level input, introducing
  incompatible behavior or defaults, or changing Terraform/provider requirements
  in a way that breaks existing consumers.
- **Minor:** Backward-compatible features, such as new optional inputs.
- **Patch:** Backward-compatible bug fixes or documentation-only changes.

Use the highest applicable bump across all changes in a release. Reset minor and
patch to zero for a major bump, and reset patch to zero for a minor bump.

Module, Helm chart, and Braintrust application versions are independent. An
application release affects module versioning only when it requires a corresponding
module change; choose the bump from that change's effect on module compatibility.

The `v2` landing branch collects changes for the planned **2.0.0 module release**.
It is separate from the BYOC V2 identity design preview.

## License and PostgreSQL corrections on v2

The customer-owned license reference is optional. Existing inline-license
resource addresses migrate through a `moved` block. An empty inline license
fails validation when installing Loop. Existing installations can still drain
with an empty input. Deployments with Loop disabled retain the option to
populate the secret later.
Switching an existing secret's ownership requires the explicit state handoff in
[licensing](licensing.md).

The default root example now enables AzureRM-managed static-setting restarts.
Consumers configure this in their own provider. Static changes can cause more
than one restart and should be reviewed for downtime. The module orders the
`pg_cron` prerequisites before publishing the connection secret. See
[PostgreSQL initialization](postgresql-initialization.md) for older pending
settings and remaining live qualification.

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

Validation uses the checked-out module directly. If you copy the example into
a separate repository, follow the [source pinning instructions](../README.md#how-to-use-this-module)
so the provider constraints match the module revision.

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

## AzureRM 5 qualification — December 11, 2026

The tested source combines this PR's Terraform configuration at `24ee88b` with
#43 at `0560eb2`, #45 at `a9a68a0`, and #46 at `84e8bd1`. The combined source
merges cleanly; its Terraform files match the frozen live-test source.

| Check | Result |
| --- | --- |
| Terraform 1.10.0 and 1.17.3: formatting, TFLint, root/example/AKS validation | Passed with AzureRM 5.15.0 and Random 3.9.1 |
| Existing combined mocked tests | 12 passed per CLI version |
| CI version matrix | Both jobs passed |
| Fresh AzureRM 5.15.0 deployment on Terraform 1.10.0 | Completed after one PostgreSQL configuration recovery apply |
| Fresh fixture with the final supported Storage argument | All 64 managed instances unchanged |
| Live AzureRM 4.81.0 → 5.15.0 upgrade on Terraform 1.17.3 | 63 unchanged, one in-place AKS profile update; zero additions, deletions, or replacements; apply passed |
| Plan after the upgrade | All 64 managed instances unchanged |
| Teardown and independent absence checks | Both first-attempt destroys passed; both states empty and all four fixture/AKS-managed resource groups absent |

The AKS update set `node_provisioning_profile.default_node_pools` from an empty
value to the provider default `Auto`; `mode` remained `Manual`. Azure confirmed
Manual provisioning, the same three pools (three system nodes and zero minimum
user nodes), managed Entra/Azure RBAC, and disabled local accounts after the update.
DNS-link and storage resources were unchanged in the upgrade plan.

Fresh 5.x creation initially used the compatible, deprecated Storage boolean.
The equivalent supported `public_network_access = "Enabled"` form was then
qualified by the fresh fixture's zero-change plan and the 4.x upgrade plan.

The 4.81.0 comparison create hit `ServerIsBusy` setting
`metrics.autovacuum_diagnostics`; the fresh 5.15.0 create hit it setting
`azure.extensions`. Each recovery plan contained 63 unchanged instances and
only the failed configuration; recovery succeeded. **The provider upgrade does
not resolve PostgreSQL configuration lifecycle reliability.** Earlier 4.x tests
also encountered busy responses resetting settings during teardown. [PR #46](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/pull/46)
subsequently added a dependency on the endpoint security-group association.
The original runs above predate that fix.

These disposable East US 2 tests used local state, an existing fixture resource
group/vault, module-managed VNet/PostgreSQL SameZone HA/Standard C0 Redis/Blob
storage, a synthetic license, and an existing sandbox administrator. The fresh
fixture exercised the example registration list against pre-registered service
namespaces. `Microsoft.AlertsManagement` was registered as a prerequisite and is
retained for sandbox use. Both teardown runs succeeded without a recovery apply.
Azure retains the two soft-deleted test vaults through December 18 under their
seven-day purge-protected retention policy; no active fixture resources remain.

The tests do not qualify a subscription with no prior registrations, remote-state
backends, least-privilege Deployment or human-support identities, application
secret mounts/Blob I/O, active Brainstore storage, Helm, Front Door, or other
networking/sizing profiles. PostgreSQL extension activation after the separately
documented first restart was not tested. Raw state, plans, and credentials are
private local artifacts and were not committed.

## Upstream references

- [AzureRM 5 upgrade guide](https://github.com/hashicorp/terraform-provider-azurerm/blob/v5.15.0/website/docs/guides/5.0-upgrade-guide.html.markdown)
- [AzureRM 5.15.0 release notes](https://github.com/hashicorp/terraform-provider-azurerm/releases/tag/v5.15.0)
- [AKS monitoring registration prerequisites](https://learn.microsoft.com/azure/azure-monitor/containers/kubernetes-monitoring-enable#prerequisites)
- [Terraform 1.17.3 release notes](https://github.com/hashicorp/terraform/releases/tag/v1.17.3)
- [Dependency lock files](https://developer.hashicorp.com/terraform/language/files/dependency-lock)

## Earlier 4.x baseline evidence

The earlier 4.80.0 → 4.81.0 comparison and its PostgreSQL create/destroy recovery
findings are preserved in the [4.x qualification record](https://github.com/braintrustdata/terraform-azure-braintrust-data-plane/blob/1cf2387aa0530aef36c3ddedbf0dc5d1200a20f2/docs/version-compatibility.md#qualification).
Those results describe the earlier candidate rather than the current 5.x baseline.


## Managed Gateway API provider baseline

The managed Gateway API profile requires AzAPI 2.14.0 or newer within 2.x for
the AKS `2026-03-01` API. The repository already locked AzAPI 2.14.0 before this
change. Existing callers with an older AzAPI lock selection must run
`terraform init -upgrade` and review their provider lock changes. No AzureRM
upgrade or Terraform resource-address migration is introduced by this profile.
