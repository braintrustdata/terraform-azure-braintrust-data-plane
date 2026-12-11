# Native runtime-IAM functional fixture

The fixture creates a workload managed identity, DNS metadata role, and native
assignment as Deployment. It creates no federation credential, AKS cluster, DNS
zone, or application. The old assignment-controller interface remains removed.

Use an isolated bootstrap with `enable_deployment_permissions=true` and select
an enrolled group. Supply its non-secret runtime fixture inputs, use an independent
backend key, and run through `scripts/deployment_executor.py`. Keep assertions,
plans, state, and evidence outside Git. The fixture's caller check prevents an
administrator apply from being counted as Deployment evidence.

The explicit role GUID is a test resource identifier, not a bootstrap permission
allowlist. Repeat normal create/update/no-change/removal with another role ID
without changing bootstrap. Inspect `plan -detailed-exitcode`: status 2 is a
difference to review, and only status 0 proves convergence. Use bounded read-only
retries for expected IAM propagation rather than reapplying to hide drift.

Direct/transitive escalation, protected-resource mutations, and unapproved-group
denial probes are explicitly deferred by the user until the cybersecurity stage.
No normal create/update result proves those denials. Preserve the historical
findings and follow the separate security matrix once authorized.

The [functional record](../../managed-byoc-v2/functional-qualification.md) tracks
the new native run; the [historical record](../../managed-byoc-v2/validation.md)
retains earlier escalation and retired-controller results.
