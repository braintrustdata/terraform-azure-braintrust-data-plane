# Bootstrap permission extraction verification

[Maintainer records](README.md) · [Customer permission guide](../permissions.md)

**December 11, 2026:** extracted bootstrap-owned permission content from HCL
into three canonical JSON permission bodies, one JSON Policy rule, and one
assignment-condition template inside `modules/byoc-bootstrap/permissions/`.
Terraform consumes those files and retains the existing resource addresses,
IDs, names, descriptions, scopes, assignments, and dependencies. This does not
introduce a fixed inventory of workload runtime roles.

The subsequent [fresh provisioning test](bootstrap-provisioning.md) also passed;
its create, convergence, and cleanup results are recorded separately from this
earlier extraction checkpoint.

## Verification

| Check | Result |
| --- | --- |
| Baseline | Local commit `d0be6ab`; retained sandbox bootstrap plan exit 0 before editing |
| Read-only post-extraction plan | Exit 0, no changes; no apply was run |
| Full saved-plan comparison | All 46 resource addresses and their planned values matched exactly; complete `planned_values` matched |
| Mock baseline comparison | All resource addresses matched; 48 IAM/Policy planned values matched across the baseline and multi-group cases, normalizing null and empty optional permission arrays |
| Required local validation | Three Terraform roots validated; seven bootstrap mocks, two runtime-fixture mocks, and five executor unit tests passed |
| Condition regression | Additional protected principals, exact privileged/bootstrap role IDs, service-principal restrictions, and both request/resource branches passed the mocked plan check |
| Infrastructure provisioning | None; automatic provider registration was disabled for read-only live planning |

The mock provider generates some random unrelated computed values. The mock
comparison therefore checks all addresses and the IAM/Policy values; the live
saved-plan comparison checks every resource value without that normalization.
The extracted condition string and encoded Policy payload matched their previous
planned values. Azure authorization probes were not repeated for this
permissions-preserving refactor.

Protected evidence is ignored under
`.local-validation/2026-12-11-permission-extraction/`: before/after saved plans,
plan logs, baseline mock events, validation results, and an equivalence summary
with permission-asset hashes. Plans may contain sensitive state; do not publish
them. Both live plans used the retained customer-administrator bootstrap root,
not a Deployment or infrastructure apply.

Existing legacy role descriptions and `validation_status` metadata were retained
to keep the extraction plan unchanged. The [readiness assessment](readiness.md)
and accepted security decision remain the status reference. Final service,
credential-lifecycle, human-access, and production-executor qualifications remain
separate from this file extraction.
