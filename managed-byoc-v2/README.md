# Azure managed BYOC access model

**Status: design preview · Work in progress.** This is an architecture review
reference. The proposed identities, permissions, and access lifecycle require
implementation and live validation before use. An experimental baseline
Deployment bootstrap and native runtime-IAM fixture are available for sandbox work.
Native Deployment permissions are implemented behind an explicit opt-in.
Functional and Deployment-only security passes are complete in the sandbox.
The measured additional IAM authority inside enrolled groups is an
[accepted MVP tradeoff](security-gate.md#accepted-mvp-workload-iam-tradeoff), with
Microsoft's documented limitation linked there. Human permission profiles and
remaining credential-lifecycle qualifications remain open.

For the operating model, data flows, and shared responsibilities, see
[Braintrust BYOC](https://docs.braintrust.dev/admin/deployment/byoc).
This package focuses on the proposed Azure deployment and access patterns.
We welcome infrastructure and security feedback on these boundaries.

## Start here

| To review | Read |
| --- | --- |
| Access model and trust limits | This page |
| Deployment identity, engineer sign-in, and onboarding | [Identity guide](identity.md) |
| Deployment permissions, bootstrap ownership, and experiment status | [Deployment contract](deployment.md) |
| Experimental Terraform bootstrap | [Bootstrap module](../modules/byoc-bootstrap/README.md) |
| Sandbox results, findings, repeat procedure, and retained resources | [Validation record](validation.md) |
| Native runtime-IAM boundary and remaining authority to assess | [Dynamic IAM decision](dynamic-runtime-iam.md) |
| Functional qualification and retirement | [Functional record](functional-qualification.md) |
| Deployment security gate and confirmed workload escalation | [Security gate](security-gate.md) |
| Preferred PIM pattern and ordinary RBAC alternative | [Diagnostics guide](diagnostics.md) |

## Deployment boundary

The model enrolls explicit workload resource groups in the customer's Entra
tenant/subscription. A dedicated subscription is the current live qualification
environment; shared-subscription support remains to be qualified. Permissions
are scoped to enrolled resource groups, cluster resources,
and deployment storage. The existing Terraform module provides the infrastructure
foundation, including AKS, networking, and data services; Helm configures the
application layer. The managed access model described here is additional work.
Use of an existing network or AKS cluster requires separate access and
connectivity validation.

The MVP uses native Azure controls and keeps dynamic runtime roles/assignments
in Braintrust's deployment workflow. Customer-managed runtime IAM and a separate
customer IAM pipeline are outside the MVP. The custom assignment-controller
experiment is discontinued. Deployment is a privileged workload administrator;
an AWS-style runtime permission ceiling is not promised. See the
[native boundary proposal](dynamic-runtime-iam.md) for the remaining authority
and qualification gates.

The onboarding goal is a standard customer-applied bootstrap backed by a reusable
Braintrust identity integration. Directory trust and Azure resource setup require
separate administrative authority, even when presented as one guided process.
See the [identity guide](identity.md#onboarding-and-authorization).

## Roles and access

The following are proposed access profiles, not published Azure role definitions.

| Access profile | Purpose | Intended access |
| --- | --- | --- |
| Deployment | Automated infrastructure and application lifecycle | Privileged management of the deployment, required state, and service configuration |
| Observer | Standing human inspection | Approved health, metrics, and metadata; excludes application content, sensitive configuration, secrets, state, and shell access |
| Diagnostics | Temporary human operations and troubleshooting | Approved operational changes, application logs, sensitive configuration, and workload sessions |

```mermaid
flowchart TB
    subgraph BT[Braintrust]
        M[Deployment service]
        H[Named engineers]
        A[Support access service]
    end
    subgraph CUSTOMER[Customer Azure environment]
        D[Deployment identity]
        O[Standing Observer assignment]
        P[Temporary named Diagnostics assignment]
        W[Selected Diagnostics workflow]
        C[Customer approver<br/>optional approval-required mode]
        I[Data plane infrastructure and AKS]
        S[(Deployment state and operation records)]
    end
    M -->|federated short-lived credentials| D
    D -->|provision and update| I
    D -->|scoped access| S
    H -->|individual Entra sessions| O
    H -->|individual Entra sessions| P
    A -.->|request named access window| W
    C -.->|approval when required| W
    W -.->|temporary grant| P
    O -->|approved health and metadata| I
    P -->|operations and troubleshooting| I
```

Deployment and human support use separate identities. Runtime workload identities
remain distinct from both. The preferred Diagnostics design uses Azure Privileged
Identity Management (PIM) to expire named assignments; ordinary RBAC with
Braintrust-managed removal remains an alternative. Observer stays assigned in
either pattern.

Diagnostics authorization is a separate choice from the grant mechanism:

| Authorization mode | Proposed behavior |
| --- | --- |
| Braintrust-managed, default | Braintrust activates named access when deeper troubleshooting is needed, with notification according to the operating agreement. Per-incident customer approval is not the default prerequisite. |
| Customer approval required, optional | An eligible engineer requests activation and customer-designated approvers approve through PIM. Customer ownership of the approval gate and protection against alternate grants require validation. |

Human access requests have a maximum duration of two hours; effective token and
session cutoff require separate qualification. The optional approval mode uses a distinct
activation flow; ordinary RBAC is an alternative for Braintrust-managed access.
The [Diagnostics guide](diagnostics.md) describes the proposed flows, licensing,
expiry limits, and open validation questions.

## Customer controls and important limits

- **Reviewable access:** customer-approved onboarding establishes the trusted
  identities, scopes, deployment storage, and audit requirements. New permission
  requirements need a reviewed update.
- **Privileged deployment:** automation can change workloads that access data.
  Narrow permissions do not eliminate that trust relationship.
- **Workload IAM authority:** native runtime delegation can provide additional
  administration inside the workload group and potentially equivalent human
  access outside the intended Diagnostics workflow. Direct recipient restrictions
  are not a transitive permission ceiling. The measured workload IAM tradeoff is
  [accepted for the MVP](security-gate.md#accepted-mvp-workload-iam-tradeoff); human
  approval isolation remains unqualified.
- **Sensitive Diagnostics:** operational access can read or modify application
  data through logs, configuration, and running workloads.
- **Independent customer control:** customer administrators retain recovery and
  revocation authority. Durable revocation must also prevent automation from
  recreating grants.
- **Separate safeguards:** scoped Azure permissions, customer-owned policy,
  retention, and audit controls need service-specific validation. Azure Policy
  and resource locks are not universal data-access or deletion barriers.
- **Explicit isolation:** deployments sharing identities or access scopes share
  that permission boundary. Names and resource prefixes alone do not isolate them.

## Preview change history

| Date | Change | What to review |
| --- | --- | --- |
| 2026-11-06 | Initial Azure architecture preview. | Federated deployment identity, group-managed human eligibility, standing Observer, named Diagnostics, and PIM versus ordinary RBAC. Implementation and effective access remain unvalidated. |
| 2026-12-03 | Clarified Diagnostics authorization, reusable onboarding, and licensing/expiry conditions. | Braintrust-managed activation by default; optional customer-approved PIM activation; group-driven B2B lifecycle; revocation and license-expiry recovery. The proposed flows still require implementation and live validation. |
| 2026-12-08 | Added the experimental Deployment bootstrap, role JSON, and runtime-IAM fixture. | Separate bootstrap/workload scopes, provisional Contributor and state grants, opt-in runtime-role authoring/conditional assignments, protected support sentinels, Loop dependencies, and local mock checks. Federation, Azure authorization, editable-role escalation resistance, and full module deployment remain unvalidated. |
| 2026-12-09 | Updated the standalone bootstrap toolchain to Terraform 1.17.2 and AzureRM 5.16.0. | Previous-patch Terraform policy, exact provider pins, scoped tfenv selection, and reviewed example dependency locks. The data-plane root upgrade is separate work. AWS-only token/signature/policy smoke passed with cleanup; Entra exchange and Azure IAM acceptance remain open. |
| 2026-12-09 | Recorded isolated Azure IAM/state validation for chunks 3–6. | Bootstrap, exact-source AWS-to-Entra exchange, wrong-source/audience rejections, OIDC state/locking/isolation, and runtime-IAM create/update/refresh/eventual no-change/removal passed. Runtime fixture/delegation and temporary AWS access removed; Azure bootstrap/state/support sentinels retained. Protected-IAM/escalation and credential lifecycle remain untested. |
| 2026-12-09 | Tested protected IAM, transitive escalation, credential revocation, and interrupted Terraform recovery. | Direct protected changes were denied, but an editable runtime role let its identity grant RBAC administrator to Deployment within the workload group. Temporary access was removed and experimental delegation retired. Trust removal blocked new exchange while an issued token still worked; Contributor removal cut off an existing token after about 77 seconds in this run. Runtime IAM delegation needs redesign before customer use; actual 24-hour token expiry and automatic renewal remain open. |
| 2026-12-09 | Probed dynamic runtime-role permission policy in the isolated sandbox. | Azure Policy allowed ordinary role creation/renaming and denied exact IAM write plus tested wildcards. Role-assignment rules cannot inspect referenced role contents, so end-to-end runtime IAM remains unaccepted; see the [decision](dynamic-runtime-iam.md). |
| 2026-12-09 | Tested a sandbox-only split between Deployment role authoring and protected runtime assignment control. | Workload Policy denied tested IAM edits; a separate federated controller granted dynamic safe roles and rejected privileged requests. The direct/transitive RBAC Administrator probes were denied. This was a software-gate experiment, subsequently discontinued; its results do not qualify the native proposal. See the [record](dynamic-runtime-iam.md). |
| 2026-12-09 | Removed the assignment-controller prototype and revised the MVP around native Azure controls. | Runtime roles remain dynamic and Braintrust-managed; customer-managed runtime IAM is outside the MVP. The baseline has no runtime delegation. Assess residual workload IAM/human-grant authority and test protected-scope containment before adding native runtime grants. See the [native proposal](dynamic-runtime-iam.md). |
| 2026-12-10 | Implemented customer-enrolled groups, native functional Deployment grants, separate state/evidence destinations, and a renewable local executor. | Resumed qualification passed runtime lifecycle in three groups, two full infrastructure/no-change plans, and Helm/application install/upgrade/readback. Both planes and all fixtures were retired; bootstrap/state/evidence and empty groups are retained. Direct/transitive security tests remain explicitly deferred. The [pause checkpoint](checkpoint-2026-12-10.md) is historical. Loop remains an unmerged/unqualified integration dependency. See the [functional record](functional-qualification.md). |
| 2026-12-11 | Began the native Deployment security gate. | Sampled protected bootstrap and unrelated-group probes were denied. A transitive path through an administrator-created privileged role granted RBAC Administrator to Deployment within an approved group; all test grants were removed. Corrected a User Access Administrator role-ID typo in source and three sandbox conditions; effective denial retest remains open. See the [security gate](security-gate.md). |
| 2026-12-11 | Completed the Deployment-only sandbox gate and accepted the native workload IAM tradeoff for the MVP. | Sampled direct/transitive protected-scope probes and move validation denied access; corrected built-in role exclusions passed live retesting. Privileged custom-role escalation inside an enrolled group remains accepted workload authority. All test resources/access were removed and bootstrap plan had no changes. See the [decision and Microsoft warning](security-gate.md#accepted-mvp-workload-iam-tradeoff); human access and remaining credential-lifecycle qualifications are separate. |
