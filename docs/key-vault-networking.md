# Application Key Vault networking

`key_vault_network_access` changes only the application vault created by this
module. The default `{}` preserves public access with Entra/RBAC authorization,
the private endpoint and linked private DNS. Caller-provided vault networking is
managed separately. Non-default networking inputs with `key_vault_id` are rejected.
The sandbox PKI vault remains private, with its TLS material managed by the
in-cluster installer.

When using an existing application vault with Loop, supply the ARM ID of the
`privatelink.vaultcore.azure.net` zone in `sandbox_vault_private_dns_zone_id`.
Both AKS clusters share one VNet. The [default example](../examples/default/main.tf)
links the zone to the new VNet before the installer accesses the private PKI
vault. If the network owner already manages the link, pass the linked zone ID
directly and omit the example link. Ensure both clusters can reach the
application vault, including its DNS record if it uses Private Link.

For an executor with stable public IPv4 egress, allow that address explicitly:

```hcl
key_vault_network_access = {
  network_acls = {
    ip_rules = ["203.0.113.10/32"] # Replace with actual public runner egress.
  }
}
```

Providing `network_acls` defaults to `default_action="Deny"` and
`bypass="AzureServices"`. With public access enabled, omitting the block leaves
the vault's current firewall rules unchanged. IPv4 addresses and CIDRs must meet
Azure's public-IP restrictions.
The allowlist is useful only with public access enabled and default Deny.
Private endpoint traffic does not need an IP allowlist.

Keep every Terraform runner's actual egress permitted during create, refresh,
upgrade and teardown. An AWS executor can use this public HTTPS path without
cross-cloud private connectivity. Authentication and scoped RBAC still apply.
AKS workloads and the sandbox installer use private DNS and the private endpoint
when they can reach the deployment VNet.

For runners with private DNS and network reachability:

```hcl
key_vault_network_access = {
  public_network_access_enabled = false
}
```

This also applies `default_action="Deny"` and `bypass="AzureServices"`.

Terraform creates and reads secrets and encryption keys through the vault data
endpoint. Creating the vault and assigning roles use Azure Resource Manager.
Private-only mode requires private access for the Terraform runner for its entire
lifecycle. A successful RBAC assignment does not provide that connectivity.
Allowlist and public-access changes can lock the runner out of subsequent secret
and key operations. Establish the intended path before tightening existing access.

Removing `network_acls`, or returning to `{}`, does not remove rules that were
already applied. Terraform plans no firewall change and the vault keeps denying
public callers. To reopen public access, set the rule explicitly:

```hcl
key_vault_network_access = {
  network_acls = { default_action = "Allow" }
}
```

The AzureServices exception admits supported trusted services, including applicable
customer-managed encryption integrations. It can remain effective with public
access disabled. Restricted application vaults require `bypass="AzureServices"`
because this module always uses customer-managed keys for PostgreSQL and storage.
Configurations combining Deny or disabled public access with `bypass="None"` are
rejected. See [PostgreSQL CMK networking requirements](https://learn.microsoft.com/en-us/azure/postgresql/security/security-data-encryption).
The exception does not admit arbitrary Azure workloads or Terraform runners.
Offline tests do not qualify these live service paths. See [Microsoft's network security documentation](https://learn.microsoft.com/en-us/azure/key-vault/general/network-security).

The standard profile retains public API access for the runner and private
workload paths. Private-only application vault qualification remains a separate
networking test. No private cross-cloud network is required by the default.
