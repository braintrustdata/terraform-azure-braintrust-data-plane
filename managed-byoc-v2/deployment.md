# Deployment permissions and bootstrap ownership

[Back to overview](README.md#start-here)

Deployment is the customer-owned managed identity used by Braintrust automation
to provision, update, and retire data-plane infrastructure and apply application
releases. The regional bootstrap installs its standing permissions
and safeguards together. Production integration and final infrastructure
qualification remain in progress.

## Preview package and execution

This preview distributes the permission package and standalone regional
bootstrap. Braintrust will supply the integrated data-plane configuration and
reviewed Terraform/Helm versions separately after qualification. Applying the
existing root module from this branch is not a complete managed BYOC setup.

A [local Deployment executor](../scripts/deployment_executor.py) is provided for
reviewed automation commands using trusted bootstrap outputs. It renews source
assertions and records operations; production orchestration and full credential
lifecycle behavior remain under qualification.

## Regional federation

The customer administrator configures one federated credential on the regional
Deployment managed identity. Braintrust supplies the issuer and dedicated role
subject for that bootstrap. Only the exact trust values belong in the regional
configuration. No AWS access keys or Azure client secret are required.

```mermaid
sequenceDiagram
    participant C as Customer administrator
    participant A as Braintrust automation
    participant E as Microsoft Entra
    participant R as Azure resources
    C->>E: Configure managed identity trust for issuer, subject and audience
    C->>A: Register reviewed identity and workload outputs
    A->>E: Exchange short-lived signed assertion for the registered identity
    E-->>A: Access token for the requested service
    A->>R: Use Deployment permissions in the approved scopes
```

Follow the [regional example](../examples/byoc-bootstrap/README.md#deployment-only)
to set up administrator state, configure exclusions and export
`deployment_identity` and `workloads`. The exchange above describes the intended
automation flow. Installation alone does not verify an end-to-end deployment.

## Bootstrap and data-plane ownership

| Owner | Resources and authority |
| --- | --- |
| Customer bootstrap administrator | Regional bootstrap group, Deployment identity and trust, initial role definitions and grants, state-account configuration, workload-group enrollment, and customer governance |
| Deployment automation | Infrastructure, application releases, runtime managed identities and federation, custom roles, and assignments inside enrolled workload groups |
| Customer directory administrator | Directory trust, external-user lifecycle, Conditional Access, and [support integration](directory-integration.md) |
| Customer recovery administrator | Independent access recovery, revocation, bootstrap changes, and final retirement |

Bootstrap is a separate Terraform submodule in this repository. It runs before
the data-plane root module and uses separate state. The data-plane module does
not call bootstrap or manage its own initial permissions. See the
[bootstrap module](../modules/byoc-bootstrap/README.md) for inputs and outputs.

One regional bootstrap can create or enroll multiple workload resource groups.
Additional groups require a customer bootstrap update. Each data plane has an
independent state container and operation-record destination. The Deployment
identity can access all enrolled groups and their designated state containers.

## Permission reference

The [permission guide](permissions.md) contains the complete Deployment
assignment map, canonical custom-role JSON files, Microsoft built-in role
references, assignment-condition template, and native Policy rule. Terraform
consumes the permission files distributed with the bootstrap submodule.

Role definitions are subscription resources, but Deployment's management grants
are assigned at enrolled groups and designated containers. There is no
subscription-wide grant to create arbitrary groups or administer the subscription.
AKS manages its node infrastructure through the cluster's own platform identity;
it does not make the node group part of the bootstrap group.

## Workload IAM authority

Deployment is a privileged administrator of enrolled groups. Azure Policy
limits runtime role definitions and RBAC conditions restrict direct grants.
Deployment can still acquire additional IAM authority within these groups
through workload identities and the roles available to them.

Microsoft documents the [custom-role gap in role-ID exclusions](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles).
There is no general permission ceiling on every identity that Deployment can
use. The [workload IAM guide](dynamic-runtime-iam.md) explains the scope and
consequences, including the limits of independent human-approval controls.

Protected bootstrap identity/trust, bootstrap-state access, and administration
of unapproved groups remain outside the intended delegation. Workload state
access in the bootstrap storage account is an explicit container-scoped grant.
Other assignments or service identities can change effective access and require
review when the environment changes.

## State and operation records

Bootstrap creates one regional storage account with separate per-plane state
and operation-record containers. Its own state uses a separate durable remote
backend chosen, provisioned, and controlled by the customer, outside Deployment's
administration and access. Retain it for future bootstrap updates, including new
group enrollment and permission changes. Local state is not a supported customer
setup. See the [bootstrap state requirements](../modules/byoc-bootstrap/README.md#bootstrap-state).

The account uses Entra authorization, disabled shared keys, versioning, and
30-day Blob/container soft deletion. Its current network profile exposes a
public HTTPS endpoint. Private-network deployment requires a reviewed connection
and DNS path for both state and infrastructure operations.

State may contain generated credentials, licenses, and encryption material.
Deployment deliberately reads and modifies it. Record-writing permissions and
retention features do not provide immutable audit storage. Customers needing
independent archival must configure and validate that separately.

## Permission changes and retirement

Runtime roles change with the data-plane module. Ordinary releases do not require
a customer-maintained inventory of role IDs. A new enrolled group, broader
bootstrap permission, external shared resource, or different trust relationship
requires a reviewed customer bootstrap update.

Review the retention plan before retiring a data plane. Preserve required data,
backups, state, and records; then remove its enrollment and associated grants
through the customer bootstrap. Managed groups and deployment storage have
Terraform destruction protection, so retirement requires an explicit ownership
and retention review. Do not use blanket bootstrap-group deletion.
