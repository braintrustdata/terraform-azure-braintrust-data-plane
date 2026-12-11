# Functional Deployment example

This configuration consumes a trusted regional bootstrap output, selects an
enrolled group, uses its independent Blob backend, and runs the actual
infrastructure module as Deployment. It includes AKS Entra authentication and
Azure RBAC with local accounts disabled. It uses small functional sizing, not
production capacity guidance. It does not change the organization's hosted API
routing. The native workload IAM tradeoff is accepted for the MVP; the final
infrastructure baseline and production execution still require qualification.

The locally integrated Azure Loop Terraform dependency is optional and remains
unmerged/unqualified. It is disabled by default. Its installer image pin is still
a TODO at the dependency checkpoint; do not count the base deployment as a Loop
pass or assume enabling it will complete a supported deployment.

Use Terraform 1.17.2. The example pins AzureRM 4.81.0, Random 3.9.1, AzAPI 2.14.0,
and HTTP 3.6.3. Bootstrap is independently pinned to AzureRM 5.16.0. Keep the
example lock file reviewed. Required provider registration belongs to bootstrap
administration; this provider disables automatic registration.

Supply the non-secret variables `bootstrap_output_file`, `workload_key`,
`deployment_name`, `braintrust_org_name`, and `vnet_address_space_cidr`. Inject
`TF_VAR_brainstore_license_key` from the approved secret store without putting it
in command arguments or committed variable files. The resulting application
secret is managed in Key Vault and is present in protected Terraform state.
Never print the API key or license during setup.

Write the selected workload's `state_backend` object into a backend config file.
Backend selection happens before Terraform variables are evaluated. Copy the
trusted bootstrap output to an immutable input snapshot for each saved plan/apply;
updating the shared JSON during apply can invalidate Terraform file values. Run each
command through the local executor, for example:

```bash
python3 ../../scripts/deployment_executor.py \
  --bootstrap-output /trusted/bootstrap-outputs.json \
  --workload default \
  --aws-profile <local-profile> \
  --journal-dir /protected/operations \
  -- terraform init -backend-config=/trusted/backend.json
```

Omit `--aws-profile` on a trusted machine executor using its ambient AWS
credential chain. It must be able to assume the exact AWS source role from
bootstrap. The executor exchanges AWS assertions into the configured Deployment
principal, disables Azure CLI/MSI fallback for Terraform, isolates the child Azure CLI
cache from the operator's cached login, refreshes a private OIDC
file, and writes structured local/cloud evidence without copying child output.
It never assigns roles. Bootstrap, Terraform provider, and backend authentication
remain separate configurations.

Use the same wrapper for a saved plan, review its scope/resources, and apply the
saved plan. No bootstrap-administrator apply counts as Deployment permission
evidence. Preserve per-command journals and Terraform state before retrying a
failed operation. Native state leases serialize writes to one backend; different
planes have independent state and locks. Never use force-unlock until the lease
owner is verified absent.

The executor interrupts its child on assertion-refresh failure or timeout and
removes its temporary assertion file. Renewing AWS assertions is distinct from
observing the Terraform provider/backend refresh after the Azure token's full
lifetime; the latter remains a separate qualification. The wrapper is a local
execution interface, not a completed Outpost production adapter.

Retirement requires a saved destroy plan scoped only to this test plane and the
agreed retain-data settings. The example disables automatic Key Vault purging;
soft-deleted vaults/keys/secrets follow Azure retention. Bootstrap storage/groups
are not destroyed with the data plane. See the
[qualification record](../../managed-byoc-v2/development/functional-qualification.md).

## Initial database setup

After the first infrastructure apply, restart PostgreSQL as Deployment so the
static extension/cron settings take effect. Use the native
[PostgreSQL restart API](https://learn.microsoft.com/en-us/rest/api/postgresql/servers/restart?view=rest-postgresql-2024-08-01)
with `restartWithFailover=false`, await completion/Ready state, and confirm no
pending restart before installing Helm. The module does not restart an existing
server automatically when static parameters change.

Terraform retains explicit permission prerequisites and AKS extension ordering;
resource arguments supply other dependencies. PostgreSQL configuration-lifecycle
`ServerIsBusy` failures remain under investigation, and the final ordering changes
need a fresh lifecycle test. Azure can also reject concurrent AKS operations as
`AnotherOperationInProgress`. On a transient failure, reconcile
state, wait for the accepted service operation to finish, and review a fresh
plan for remaining changes. Native `terraform apply -parallelism=1` is a
sequential recovery option when Azure rejects overlapping operations, including
teardown of older state. Do not blindly replay the old plan. The live
qualification used this recovery path; dependency fixes reduce known races but
do not provide a CSP-wide no-retry guarantee.

## Helm handoff

The non-secret `helm_handoff` output supplies the tenant, application managed
identity client ID, Key Vault name, and Azure object-storage names. Map its
`object_storage` value under `objectStorage.azure` in Helm. Set that client ID
on both `api.serviceAccount.azureClientId` and
`brainstore.serviceAccount.azureClientId`, as well as
`azure.keyVaultCSIclientID`; the CSI client alone does not configure pod identity.
The module's federated subjects use namespace `braintrust` and service accounts
`braintrust-api` and `brainstore`. Keep those names aligned.

Retrieve the AKS user kubeconfig through Deployment, then use native
`kubelogin convert-kubeconfig -l workloadidentity`. The executor supplies
`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, and `AZURE_FEDERATED_TOKEN_FILE` for the
same Deployment identity. Run kubectl/Helm through the executor so these refer
to a live assertion. Do not use an administrator kubeconfig as permission proof.
See [native kubelogin workload federation](https://azure.github.io/kubelogin/concepts/login-modes/workloadidentity.html).

Install a separately pinned/reviewed Helm chart using Key Vault secret
references. Do not copy image tags from the old Azure CI rendering fixture.
The current-chart integration and runtime results are recorded in the
qualification ledger. Keep organization routing unchanged during sandbox checks.
