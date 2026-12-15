# Azure application qualification

Functional qualification on December 14, 2026 used disposable resources and a
Braintrust-owned test organization. These results apply to this profile; they are
not production load, availability, ingress, or BYOC identity qualification.

## Versions and profile

| Component | Tested version or configuration |
| --- | --- |
| Terraform / AzureRM / Random | 1.17.3 / 5.15.0 / 3.9.1 |
| Module candidate | Combined #43 `0560eb2`, #45 `a9a68a0`, #46 `e57a10e`, #47 `204c195`, #48 `d4cb70b`, on `v2` `c4a7ad2` |
| Helm chart | Published 7.6.0; OCI digest `sha256:4e943a7a6b868e193307beaf89902cda5ba0adda5e392a142ebaeb21c38488ee` |
| Application | API, Brainstore, and Gateway v2.27.0 |
| AKS | 1.36.6; managed Entra and Azure RBAC, local accounts disabled |
| Nodes | Three D2as_v6 system nodes; D4s_v6 services and D8ds_v6 Brainstore pools, each initially one node with maximum two; managed OS disks |
| Brainstore | One reader, fast reader, and writer; each with a 64 GiB local CSI volume and 32 GiB cache file budget |
| PostgreSQL | 15, GP_Standard_D2ds_v5, 32 GiB/P4, SameZone HA; private endpoint |
| Redis | Managed Redis Balanced_B5, HA enabled, NoCluster, TLS on port 10000; public access disabled and private endpoint enabled |
| Object storage | Premium ZRS, shared keys disabled; three containers, private endpoint |
| Key Vault | Existing fixture vault, RBAC authorization, public endpoint enabled; workload identity reads secrets through CSI |
| Application exposure | ClusterIP services and loopback port-forwarding; Front Door and Loop disabled |

The initial full infrastructure apply used #46 `a66e7a4`; the fixture source was
then updated to `e57a10e` for recovery and a separate fresh database regression.
No customer resources or existing deployments were used.

## Results

| Check | Result |
| --- | --- |
| Output projection and rendering | Nine unit tests; 40 core and 43 core/Gateway manifest checks passed. The new render CI and existing Terraform CI passed. |
| Startup and migrations | Both core installation and Gateway-enabling upgrade completed their migration Jobs, startup gates, and readiness checks. |
| Workload identity and secrets | Federated token exchange and all five required Key Vault secret mounts passed without storing application credentials in the renderer. |
| Blob storage | Synthetic write/read/delete passed in `brainstore`, `responses`, and `code-bundles` with the application's managed identity. |
| Managed Redis | TLS, authentication, PING, multi-key transactions, and multi-key Lua passed; probe keys were deleted. Existing chart secret wiring worked without Helm template changes. |
| Brainstore cache | All three 64 GiB volumes bound through `localdisk.csi.acstor.io` on the Brainstore pool. A running reader mounted the block-backed filesystem at `/mnt/tmp/brainstore`. |
| Core application | Created one synthetic project, inserted a log event through the Azure API, and queried the same event through Brainstore successfully. |
| AI Gateway | Health returned 200; an unauthenticated request returned 401. Real `gpt-4o-mini` completions passed both directly and through the Azure API with Gateway routing enabled. SSE returned events and `[DONE]`. |
| Scaling | API and Gateway each scaled 1 → 2 → 1 ready replicas. Synthetic queries and Gateway health passed at both checkpoints. The services pool grew 1 → 2 ready nodes; original autoscaler bounds were restored. Automatic scale-down and production availability were not tested. |
| Terraform stability | After restoring pool bounds, all 65 primary managed instances were unchanged in the subsequent plan. |
| PostgreSQL ordering regression | The separate fresh database deployment passed on its first attempt; its initial plan left all 19 instances unchanged. Terraform restored a deliberately changed dynamic setting with one in-place update. The post-update plan left all 19 instances unchanged. All 19 instances then destroyed on the first attempt; the regression state is empty. |
| Cleanup | Both Terraform destroys passed first attempt; both managed states are empty. The fixture and AKS-managed resource groups are independently confirmed absent. Synthetic project, Helm release, namespace, and cache PVs were removed; port-forwards stopped. Two soft-deleted test vault records remain under seven-day retention. |

## Findings and limits

- The Gateway upgrade needed a second services node while old/new API pods,
  Gateway, and the migration Job overlapped. The pending Job triggered an
  autoscaler event; the test also temporarily set the minimum to two. The profile
  allows two nodes. A single-node cap does not provide enough rollout capacity.
- The initial apply encountered `ServerIsBusy` on
  `metrics.collector_database_activity` despite waiting for the private endpoint.
  Activity Logs showed the subsequent endpoint security-group association updating
  PostgreSQL networking at the same time. Retrying the one missing setting worked.
  #46 now also waits for that association before six settings and database creation.
  A separate fresh database-only creation passed without recovery, and an in-place
  configuration update and complete teardown passed on the first attempt. One successful lifecycle
  does not guarantee that an intermittent error has been eliminated.
- The workload-identity probe used the existing fixture vault's public endpoint.
  Private Key Vault DNS/connectivity is not established by this run. Blob, Redis,
  and PostgreSQL private endpoints were included.
- Managed Redis replacement/migration from an existing Azure Cache for Redis was
  not tested. Neither were external ingress/TLS/timeouts, production load,
  upgrade availability, customer workforce federation, Observer/Diagnostics/PIM,
  or Loop. These remain separate work packages.
