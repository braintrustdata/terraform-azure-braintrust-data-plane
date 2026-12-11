# Maintainer records

[Customer access model](../README.md)

This directory holds implementation status, qualification evidence, historical
experiments, and handoff notes. Customer-facing guarantees and installation
ownership are described in the [access model](../README.md),
[Deployment guide](../deployment.md), and [workload IAM guide](../dynamic-runtime-iam.md).

| Record | Purpose |
| --- | --- |
| [Deployment readiness](readiness.md) | Current assessment, packaging differences, dependencies, and repeat qualifications |
| [Fresh bootstrap provisioning](bootstrap-provisioning.md) | Fresh JSON-backed create, readback, convergence, and cleanup |
| [Permission extraction](permission-extraction.md) | JSON/template refactor and read-only plan equivalence |
| [Human permissions and bootstrap wiring](human-permissions.md) | Review decisions, opt-in definitions/Observer bindings, local checks, and deferred qualification |
| [Routine Observer live pass](observer-routine.md) | Role-creation correction, group-only reads/denials, provider prerequisite, scope limits, and cleanup |
| [Deployment security gate](security-gate.md) | December 11 direct/transitive results, accepted tradeoff, limits, and cleanup |
| [Functional qualification](functional-qualification.md) | December 10–11 infrastructure, Helm/application, state/recovery, and retirement evidence |
| [Historical validation](validation.md) | Earlier fixtures, failures, and discarded controller experiment |
| [Pause checkpoint](checkpoint-2026-12-10.md) | Historical resume instructions; use current records before acting |
| [Development history](history.md) | Detailed implementation and qualification chronology |

Raw state, credentials, saved plans, and protected logs remain ignored under
`.local-validation/`. Do not move those artifacts into documentation.

## Local checks

Use the repository's bootstrap toolchain and run
`TFENV_TERRAFORM_VERSION=1.17.2 bash scripts/validate-byoc-bootstrap.sh` from the
repository root. The standalone bootstrap pins AzureRM 5.16.0; the data-plane
example pins AzureRM 4.81.0 separately. These are distinct Terraform roots and
provider lock files. Validation and mocks do not prove Azure authorization.

Live tests require the authorized sandbox scope and independently verified
callers. Record current grants, API paths, outcomes, and cleanup. Future changes
to the deployed operation set require affected functional and boundary checks;
the existing records do not qualify a different module/chart revision.
