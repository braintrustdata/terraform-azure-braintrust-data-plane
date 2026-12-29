# Managed Gateway API substrate

`aks_gateway_api` prepares a module-created application AKS cluster for the
AKS-managed `approuting-istio` GatewayClass. The default is `null`, which leaves
managed ingress untouched and creates no public IP or ingress rule.

## Provider setup

The module applies the AKS Gateway API settings with the AzAPI provider, which
does not read the `azurerm` provider block. Configure `azapi` in the root module
with the same subscription, tenant and credentials before setting
`aks_gateway_api`. If the `azurerm` block sets credentials explicitly, set the
matching arguments here too.

```hcl
provider "azapi" {
  subscription_id = "<your-azure-subscription-id>"
  tenant_id       = "<your-azure-tenant-id>"
}
```

## Public frontend

Add these arguments to the data plane module call alongside the existing inputs.

```hcl
create_aks_cluster = true
enable_front_door  = false

aks_gateway_api = {
  public_frontend = {
    allowed_source_cidrs = ["203.0.113.0/24"] # Replace with permitted client ranges.
  }
}
```

The module enables the managed Gateway API CRDs and application routing
controller, reserves a static Standard IPv4 in the deployment resource group,
and allows TCP 443 from the supplied IPv4 CIDRs to that address on the
module-managed services subnet NSG. Public clients require an explicit source
list. Use `0.0.0.0/0` only when access from all IPv4 clients is intended. Keep the
application Gateway's `loadBalancerSourceRanges` consistent with these CIDRs.
The rule's `nsg_rule_priority` defaults to `200` and can be changed if another
inbound rule already uses it. The module adds no port 80 rule.

The reserved address is billable before it is attached. Applying this profile
alone creates no Gateway, listener, HTTPRoute, certificate, DNS record or
application release. TLS, hostname matching and API authentication belong to
the application deployment. Existing Front Door deployments remain supported
when this profile is unset. The two profiles cannot be enabled together.

Set `aks_gateway_api = {}` to enable the controller without reserving a public
frontend. This does not establish a private deployment or its network access.

## Existing networks

With `existing_vnet`, the module still reserves the optional public IP but does
not modify any existing NSG, subnet or network identity grants. Before enabling
the public frontend, the network owner must configure and verify the services
subnet and NIC rules, permitted client CIDRs, load-balancer probes and necessary
network permissions. Set `public_frontend.existing_vnet_access_confirmed = true`
after that coordination. This flag records the caller's confirmation and cannot
verify effective Azure network access. The existing empty
`services_network_security_group_id` output for external VNets is unchanged.

## Application contract

The `aks_gateway_api` output is `null` when unmanaged. Otherwise it contains
`enabled`, `gateway_class_name`, and an optional `public_frontend` object with
`id`, `name`, `resource_group_name`, `ip_address` and `allowed_source_cidrs`.
Only resource references cross this boundary. Keep the address in the
infrastructure state and pass selected outputs to the application root.

Bind the generated Gateway Service to the reserved IP through its per-Gateway
configuration using these supported annotations.

```yaml
service.beta.kubernetes.io/azure-pip-name: <public_frontend.name>
service.beta.kubernetes.io/azure-load-balancer-resource-group: <public_frontend.resource_group_name>
```

AKS manages the load balancer and its attachment to the reserved IP. The existing
control-plane identity already has Contributor in the deployment resource group,
which covers the module-created address. This profile adds no identity grants.
Runtime workload identities, support roles and the separate Loop sandbox are
unchanged.

The output waits for the ARM update and any module-managed subnet rule. Before
installing the application, separately verify the CRDs and accepted
`approuting-istio` GatewayClass. An ARM success alone does not prove controller
or application readiness. The application must use only HTTPS 443, bind the
expected address, and verify TLS and routing before publishing client DNS.

## Updates and removal

AzureRM 5.15.0 lacks the managed Gateway API fields. The module uses an
[AzAPI update](https://registry.terraform.io/providers/Azure/azapi/2.14.0/docs/resources/update_resource)
with API version `2026-03-01` and requires AzAPI 2.14.0 or newer within 2.x,
after the user node pools and Container Storage
extension. The update has a 30-minute timeout. The managed CRDs remain installed
when the controller is disabled.

The module ignores changes to the AzureRM `web_app_routing` block on the cluster.
AzureRM can report the Gateway API settings as that block, and removing it would
clear them.

**To disable routing while retaining AKS**, first remove the application Gateway
and its generated Service. Confirm Azure has detached the reserved IP. Keep the
configuration and set `aks_gateway_api.enabled = false`, then apply. This sends
`mode = "Disabled"` to AKS. Retain `public_frontend` to keep the address reserved.
Once disablement is verified, remove `public_frontend` to release its IP and rule,
or set the complete `aks_gateway_api` value to `null` to release management.

**Setting the profile to `null` directly does not disable an enabled controller.**
Deleting an `azapi_update_resource` only removes Terraform's update record.
Use the explicit disable-and-apply step for a retained cluster. Never remove the
managed CRDs while other installations use them.

**For whole-stack deletion**, withdraw client DNS and complete its TTL drain and
certificate retirement first. Destroy the application while its controllers are
available. Confirm the generated Service is gone and Azure reports the public
IP detached before destroying infrastructure. A completed Helm uninstall alone
does not establish detachment. Keep the address on a failed check and retry.
Whole-cluster deletion can retain the managed routing feature until AKS itself
is deleted. Never destroy shared certificate or DNS infrastructure here.

## Validation boundaries

Mocked tests exercise default compatibility, the enable/disable update, frontend
retention, output wiring, client CIDRs, priority validation, existing-network
ownership and invalid profile combinations. They do not prove Azure control-plane
reconciliation or network reachability. Prior disposable AKS qualification
established the API payload, traffic path and infrastructure-owned address
lifecycle. Validate the integrated module's live update, disable, re-enable,
no-op and teardown sequence in the sandbox before release.

## References

- [AKS application routing with Gateway API](https://learn.microsoft.com/en-us/azure/aks/app-routing-gateway-api)
- [AKS Service customization](https://learn.microsoft.com/en-us/azure/aks/istio-gateway-api#service-customization-allow-list-fields)
- [Azure Load Balancer annotations](https://cloud-provider-azure.sigs.k8s.io/topics/loadbalancer/)
