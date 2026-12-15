# Azure AKS application reference

This example connects the Azure Terraform module to the Braintrust Helm chart.
It covers workload identity, Key Vault secret sync, Blob storage, Brainstore local
cache volumes, and AI Gateway. Front Door/Private Link ingress and Loop are separate.

This is a **functional-validation profile for a new deployment**, not production
capacity or availability sizing. It targets the planned module 2.0.0 candidate and
Helm chart **7.6.0**, with application images pinned to **v2.27.0**. The module's
pending authentication, permission, ordering, provider, and Managed Redis changes
must be included before using this example. No release tag is implied.

## Infrastructure prerequisites

Use the [Terraform example](../default) to provision the substrate first. The optional
[`functional_override.tf.example`](functional_override.tf.example) supplies the small
profile: copy it into `../default/` as `functional_override.tf`, fill in the deployment
and organization names, and provide the license through the example’s existing
sensitive variable. It selects the local module checkout; that checkout must include
the pending 2.0 prerequisites listed above. Do not commit deployment-specific values.

For the
small profile in `values.yaml`, use a services pool with at least four vCPUs and
16 GiB memory, and a Brainstore pool with at least eight vCPUs, 32 GiB memory,
and enough local NVMe capacity for three 64 GiB volumes plus driver overhead.
The qualification candidate uses `Standard_D4s_v6` and `Standard_D8ds_v6`, respectively,
with managed OS disks, minimum one node per user pool, and maximum two. Availability
varies by subscription and region; this is not a universal sizing recommendation.
Allow capacity for migrations and rolling-update surge as well as steady-state
pods. Enabling Gateway during qualification needed a second services node while
the old API, its replacement, Gateway, and the migration Job overlapped. The profile
allows two nodes; a single-node cap can prevent the upgrade from progressing.

Install Azure Container Storage v2 through the module. Its local CSI driver is
`localdisk.csi.acstor.io`; this profile enables the chart's matching StorageClass.
The 32 GiB cache file budget is smaller than each 64 GiB volume. Local cache data
is ephemeral; durable objects remain in Blob storage.

Use the namespace **braintrust** and service accounts **braintrust-api** and
**brainstore**. They match the module's existing federation subjects. Custom names
require corresponding Terraform federation changes and are outside this example.

For managed Entra/Azure RBAC clusters, arrange Kubernetes installer permissions
before Helm installation. Cluster-management permissions alone do not establish
Kubernetes authorization. This example does not implement BYOC human support roles.
Complete the [first-deploy PostgreSQL restart](../../README.md#31-restart-postgresql-first-deploy-only)
before installing the application.

## Connect Terraform outputs to Helm

The renderer reads only the non-secret outputs needed by the chart. It does not
copy passwords, license values, kubeconfigs, or unrelated sensitive outputs.
It accepts both the root module's `helm_object_storage_values` and the default
example's individual storage account output.

```sh
terraform -chdir=../default output -json | python3 render_values.py \
  --org-name '<Braintrust organization name>' > generated-values.json
```

If Terraform uses an existing vault and its `key_vault_name` output is empty, add
`--key-vault-name '<existing vault name>'`. The workload identity client ID is used
for both Kubernetes service accounts and the Key Vault CSI configuration. Keep
secret values in Key Vault; they are synced into `braintrust-secrets` by the chart.
The Gateway reads that secret's `REDIS_URL`, including Managed Redis's TLS port;
there is no separate Redis address to hardcode in Gateway values.

## Local checks

Requires Python 3, Helm, and yq v4. These checks do not contact Kubernetes or create
Azure resources. Pull the selected chart, then validate the output/manifest contract:

```sh
helm pull oci://public.ecr.aws/braintrust/helm/braintrust --version 7.6.0 \
  --untar --untardir /tmp/braintrust-azure-chart
python3 -m unittest discover -s . -p 'test_*.py'
python3 check_render.py --chart /tmp/braintrust-azure-chart/braintrust
```

The default contract fixture contains synthetic IDs. To check actual outputs,
pass a local Terraform-output JSON file with `--outputs`, plus `--org-name` if the
output has no organization name. Do not commit a full Terraform-output dump: it
can contain secrets unrelated to this renderer.

## Core application, then Gateway

First verify that the current Kubernetes context is the intended test cluster.
Install the core application with Gateway disabled for the first checkpoint:

```sh
helm upgrade --install braintrust oci://public.ecr.aws/braintrust/helm/braintrust \
  --version 7.6.0 --namespace braintrust --create-namespace \
  -f values.yaml -f generated-values.json \
  --set aiGateway.enabled=false --set aiGateway.useGateway=false \
  --wait --wait-for-jobs --timeout 25m
```

The optional workload-identity probe exercises secret mounts, synthetic Blob
read/write/delete in all three containers, and authenticated Redis transactions/Lua.
After the chart has created its service account and SecretProviderClass, run:

```sh
terraform -chdir=../default output -json | python3 checks/render_probe.py \
  --org-name '<Braintrust organization name>' | kubectl apply -f -
kubectl -n braintrust wait --for=jsonpath='{.status.phase}'=Succeeded \
  pod/azure-reference-probe --timeout=5m
kubectl -n braintrust logs azure-reference-probe
kubectl -n braintrust delete pod,configmap azure-reference-probe
```

The probe uses the API service account, deletes only its uniquely named test blobs
and Redis keys, and prints check results without secret contents. It is an explicit
manual check, not a Helm hook. Select the intended Kubernetes context first.

Verify migrations, API/Brainstore readiness, Key Vault mounts, Blob read/write/delete,
Redis authentication, and local cache binding/placement. These require live checks;
a successful render does not qualify them. Use only synthetic test objects and
record the exact module/chart revisions, settings, findings, and cleanup evidence.

Then enable the profile's Gateway and validate it:

```sh
helm upgrade --install braintrust oci://public.ecr.aws/braintrust/helm/braintrust \
  --version 7.6.0 --namespace braintrust \
  -f values.yaml -f generated-values.json --wait --wait-for-jobs --timeout 25m
kubectl -n braintrust port-forward service/braintrust-api 8000:8000
# In another terminal, when testing the Gateway directly:
kubectl -n braintrust port-forward service/braintrust-ai-gateway 8080:8080
```

Configure a working model-provider credential in the Braintrust application, and
authenticate test requests with a Braintrust API key for the test organization.
Verify Gateway health, authentication, Redis connectivity, a real model completion,
and streaming. A hosted comparison request can establish that the provider
configuration works before testing the Azure service.
The Services remain ClusterIP. This checkpoint does not qualify external ingress,
Front Door, Private Link, external TLS, production load, or upgrade availability.

## Qualification and cleanup

See [qualification results](QUALIFICATION.md) for the tested scope and outstanding
checks. Before destroying a disposable fixture, uninstall its Helm release and
remove only its owned test namespace, then destroy that fixture's Terraform state.
Delete any synthetic control-plane test projects created by the run. Verify the
fixture resource group and AKS-managed resource group are absent. Azure can retain
soft-deleted, purge-protected Key Vault records after active resources are removed.
