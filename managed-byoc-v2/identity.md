# Deployment and identity

[Back to overview](README.md#start-here)

**Status: design preview · Work in progress.** These are proposed trust and
deployment patterns. An [experimental Deployment bootstrap](deployment.md) adds
initial permission definitions and a sandbox runtime-IAM fixture. It does not
implement the workforce integration or accepted support-role permissions.

## Deployment identity

The proposed model uses a customer-owned user-assigned managed identity dedicated
to the customer deployment boundary. Microsoft Entra workload identity federation
exchanges proof of an approved Braintrust workload identity for short-lived Azure
access tokens. This avoids storing a customer client secret in Braintrust's
deployment service.

```mermaid
flowchart TB
    subgraph BT[Braintrust]
        B[Deployment service]
        X[Authorized deployment operation]
        B -->|start operation| X
    end
    subgraph CUSTOMER[Customer Azure environment]
        T[Entra token service]
        D[Deployment managed identity]
        R[Approved Azure and AKS resources]
        S[(Protected deployment storage)]
        D -.->|configured federation trust| T
        D -.->|scoped permissions| R
        D -.->|scoped permissions| S
    end
    B -->|signed workload identity proof| T
    T -->|Azure access tokens| X
    X -->|provision and update| R
    X -->|state and operation records| S
```

The intended boundary is the exact trusted workload identity, tenant, and assigned
resource scopes. Deployment receives the permissions needed for Terraform and Helm
operations. Runtime identities receive their own service permissions. Support
activation uses a separate workflow from deployment execution. The native MVP
must still assess whether effective workload IAM authority can create equivalent
human grants; workflow separation is not proof of an independent Azure boundary.

Azure evaluates the identity's effective assignments, including inherited and
indirectly obtained access. This is not an AWS-style permissions boundary. An
operation identifier supports audit correlation; it does not narrow access.
See the [native runtime-IAM proposal](dynamic-runtime-iam.md).
Federation also does not establish network connectivity: access to private AKS
and service endpoints requires a reviewed network and DNS path.

Token renewal across long operations, separation between customer deployments,
and behavior after trust or permission removal require validation. Stopping new
token issuance does not immediately invalidate previously issued credentials.
See [Microsoft's federation overview](https://learn.microsoft.com/en-us/entra/workload-id/workload-identity-federation).

## Named engineer access

Braintrust engineers authenticate through the Braintrust workforce identity
provider and a Braintrust Entra home identity. The design reuses that workforce
integration across customers. Customer Entra B2B collaboration represents each
engineer individually as a guest in the customer tenant, where the customer
applies its external-access, MFA, and device requirements.

Braintrust maintains support-group eligibility centrally. Native Entra
cross-tenant synchronization of approved users and security groups is the
preferred lifecycle candidate. Customer resource roles remain defined and
assigned in the customer environment; synchronization does not copy Azure role
permissions. Bootstrap configuration references stable groups, not a maintained
list of engineers. Supported automation, licensing, and lifecycle behavior still
need validation. See [cross-tenant synchronization](https://learn.microsoft.com/en-us/entra/identity/multi-tenant-organizations/cross-tenant-synchronization-overview).

```mermaid
flowchart TB
    subgraph BT[Braintrust]
        S[Workforce SSO]
        H[Entra home tenant<br/>named users and support groups]
        S -->|sign-in| H
    end
    subgraph CUSTOMER[Customer Azure environment]
        U[Named B2B guests<br/>and support groups]
        O[Standing Observer assignment]
        D[Named Diagnostics assignment<br/>after activation]
        R[Approved Azure and AKS resources]
        U -->|group-based access| O
        U -->|individual session after activation| D
        O -->|approved health and metadata| R
        D -->|temporary troubleshooting access| R
    end
    H -->|B2B sign-in| U
    H -.->|cross-tenant provisioning candidate| U
```

Observer is assigned to the approved support group. A Diagnostics request selects
an eligible engineer and resolves that person to their customer-tenant identity.
The temporary grant is individual, so opening a window does not elevate the
entire support group. Opening or closing that window does not change workforce
assignments or group membership. See [Diagnostics](diagnostics.md) and
[Entra cross-tenant controls](https://learn.microsoft.com/en-us/entra/external-id/cross-tenant-access-overview).

Synchronization manages the support cohort, not the Diagnostics timer. Stopping
synchronization alone does not remove existing identities or grants. Offboarding
must also reconcile active Diagnostics windows and prevent automation from
recreating revoked access.

## Onboarding and authorization

The proposed standard onboarding package has two administrative components:

| Component | Customer approval and setup |
| --- | --- |
| Directory integration | B2B trust, approved provisioning scope, guest/group lifecycle, and applicable external-access policies |
| Azure resource bootstrap | Deployment identity and federation trust, roles and scopes, protected deployment storage, and audit destinations |

Directory administrators authorize the identity integration. Subscription
administrators authorize resource roles and scopes. These can form one guided
onboarding process, but subscription ownership alone does not authorize directory
administration. The automation and consent steps required for a single unattended
bootstrap remain under validation.

Provisioning, external-access policies, and PIM have separate licensing
requirements. Confirm the applicable prerequisites in each tenant. Choosing
ordinary RBAC avoids the PIM scheduling dependency; it does not establish that
the entire human-access integration is license-free.

AKS access must preserve individual attribution and enforce the intended
permissions without shared administrator credentials. Azure management access
and Kubernetes authorization require separate review.

Observer needs a tested allowlist. Generic Reader access, broad read permissions,
or the absence of data-plane permissions do not prove that sensitive content is
inaccessible. Review logs, resource configuration, inherited grants, and
Kubernetes access together before accepting the profile as data-blind.
See [Azure log-access behavior](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access).
