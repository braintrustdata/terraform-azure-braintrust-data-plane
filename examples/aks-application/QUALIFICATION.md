# Azure application qualification

Qualification is in progress on a disposable sandbox fixture. This is evidence for
the selected functional profile, not a production readiness claim.

- Terraform 1.17.3, AzureRM 5.15.0; combined module candidates #43, #45, #46, #47, #48.
- Published Helm 7.6.0, application images v2.27.0; Loop and external ingress disabled.
- Nine renderer tests, 40 core manifest checks, and 43 core/Gateway manifest checks passed.
- Core migrations, API and all three Brainstore roles became ready. A synthetic
  project log was inserted and queried through Azure Brainstore successfully.
- Workload identity retrieved Key Vault secrets, read/wrote/deleted synthetic blobs
  in all three containers, and exercised Managed Redis TLS/authentication,
  multi-key transactions, and Lua. Three 64 GiB local CSI cache volumes bound.
- All 65 infrastructure instances were unchanged in the subsequent Terraform plan.
- Gateway model/streaming, replica/node scaling, PostgreSQL ordering regression,
  and complete fixture cleanup are still being checked.

The first infrastructure apply encountered PostgreSQL `ServerIsBusy` for one
configuration. A retry recovered it. The endpoint-association dependency candidate
is under a separate fresh database-only test; recovery alone does not prove it fixes
the intermittent error. The completed runtime checks used an existing fixture Key
Vault with its public endpoint enabled. Private Key Vault networking is not qualified
by those checks; Blob, Redis, and PostgreSQL use private endpoints.
