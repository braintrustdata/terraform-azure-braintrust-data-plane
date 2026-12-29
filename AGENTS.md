# Braintrust Azure Data Plane - Terraform Module

This is a Terraform module that provisions Azure infrastructure for the Braintrust hybrid data plane on Azure Kubernetes Service.

## Module Structure

```
├── main.tf, variables.tf, outputs.tf, data.tf, versions.tf   # Root module - orchestrates submodules
├── modules/
│   ├── database/       # Azure Flexible PostgreSQL + private endpoint + CMK
│   ├── front_door/     # Azure Front Door Premium + Private Link Service (optional)
│   ├── k8s/            # AKS cluster + node pools + Workload Identity federation
│   ├── kms/            # Azure Key Vault + private endpoint
│   ├── redis/          # Azure Cache for Redis, optional Azure Managed Redis (create_managed_redis / use_managed_redis) + private endpoints
│   ├── sandbox-service/ # Loop sandboxes: AKS cluster of Firecracker workers, installed by a Kubernetes Job
│   ├── storage/        # Storage account + blob containers + CMK + managed identity
│   └── vnet/           # VNet, subnets, NSGs, private DNS zones
├── examples/
│   └── default/        # Production example
└── moved.tf            # State migration for resource group refactor
```

### Key architecture concepts

- **Pure infrastructure module.** This module creates VNet, AKS, PostgreSQL, Redis, Azure Storage, Key Vault, and optionally Azure Front Door. It does not manage application-level configuration (environment variables, image tags, etc.). All application config lives in the Helm chart deployed on top of this infrastructure. The one exception is the Sandbox Service, enabled by default through enable_loop_runtime: `sandbox_service_version_tag` selects the worker chart and images, and `loop_runtime_helm_values` passes the same release to the Helm chart as the Loop Runtime image tag.
- **`deployment_name`** prefixes all resource names and must be unique per deployment.
- **Single storage account with three containers:** `brainstore` (index, WAL, locks), `responses` (response cache, shared with API layer), `code-bundles`. The `responses` container is shared between the API and Brainstore - the Helm chart isolates Brainstore data under a `/brainstore-cache` subpath.
- **Workload Identity** uses AKS OIDC + federated credentials. Both the `braintrust-api` and `brainstore` Kubernetes service accounts have federated credentials registered against a single managed identity with `Storage Blob Data Contributor` on the storage account.
- **Sandbox Service** (`enable_loop_runtime`) runs its installer as a Kubernetes Job on the sandbox cluster, created through the aliased `kubernetes.sandbox_service` provider. Only enabled callers map that alias to the module’s default Kubernetes provider. The installer checks the cluster CA before creating its namespace. Sandbox PKI uses a separate private vault. Never point it at the main cluster.
- **Azure Front Door** is optional and requires a two-phase deployment: first apply creates infra, second apply (after Helm) enables Front Door. The Private Link Service connection requires manual portal approval.

## Critical Safety Constraints

### Release Versioning

Follow the [module release versioning policy](docs/version-compatibility.md#module-release-versioning)
when preparing releases. Use the highest applicable major/minor/patch bump;
removing a top-level Terraform input is a breaking change. Version this module
independently from the Helm chart and Braintrust application.

### Storage Container Naming

The three blob containers (`brainstore`, `responses`, `code-bundles`) are referenced by name in Helm chart values. Renaming or recreating containers would orphan existing data. The `responses` container is shared between the API layer and Brainstore cache - the Helm chart manages subpath isolation.

### Front Door Routes

Unlike AWS API Gateway (which has an explicit route allowlist), Azure Front Door routes `/*` to the backend. No route-level changes are needed when new application endpoints are added.
