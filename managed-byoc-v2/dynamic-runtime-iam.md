# Workload IAM safeguards and limits

[Back to overview](README.md#start-here) · [Deployment permissions](deployment.md)

Braintrust's deployment workflow manages runtime IAM as the data plane changes.
Customers establish the initial trust and allowed resource groups through the
regional bootstrap. The design uses native Azure scopes, RBAC conditions, and
Policy and accepts broad workload authority inside those groups.

## Resource boundary

| Scope | Deployment authority |
| --- | --- |
| Enrolled workload groups | Infrastructure and dynamic runtime IAM administration, plus required workload data and AKS access |
| Designated state containers | Read, write, delete, and state locking |
| Designated operation-record containers | Write/add records; overwriting is possible |
| Protected bootstrap identity, trust, and storage-account configuration | No management grant |
| Bootstrap Terraform backend | Must remain outside Deployment's granted storage access |
| Unapproved groups, subscription administration, and directory administration | Outside the delegated scope |

Regional bootstraps share a customer subscription when configured to do so.
A group boundary depends on effective grants, including inherited access and
identities available to the workloads. Names and tags alone do not restrict
permissions. Shared networks and other resources outside enrolled groups need
separate review.

## Native safeguards

The [permission guide](permissions.md) links the exact custom-role JSON, Policy
rule, condition template, and built-in definitions consumed or referenced by
bootstrap, together with their assignment scopes.

- Contributor is scoped to the enrolled workload groups. Additional grants
  provide runtime IAM and required service data access.
- Assignment conditions restrict direct recipients to service principals,
  exclude protected principals, and block listed privileged and bootstrap roles.
- Bootstrap-owned role-content Policy rejects specified IAM permissions and
  broad namespace wildcards in runtime definitions written at enrolled scopes.
- Protected bootstrap definitions include assignable scopes that require
  authority beyond Deployment's workload grants to change.
- State and operation-record data permissions target designated containers;
  they do not grant management of the bootstrap storage account.

Azure role assignments are additive. Excluding an action from one role does not
cancel an allowance from another. See [Azure role-definition semantics](https://learn.microsoft.com/en-us/azure/role-based-access-control/role-definitions#notactions).
Customer controls and native service restrictions must be assessed with the
complete set of effective permissions.

## Workload IAM limits

Azure delegation conditions inspect the role ID and the recipient's identity
or type. They do not inspect the referenced role's permission contents to
provide a general rule that excludes all IAM-administration roles. See
[Microsoft's supported delegation attributes](https://learn.microsoft.com/en-us/azure/role-based-access-control/conditions-authorization-actions-attributes).

Microsoft explicitly warns that blocking known privileged role IDs does not
block another custom or newly added role that permits assignments, unless its
ID is also excluded. See [Microsoft's delegation warning](https://learn.microsoft.com/en-us/azure/role-based-access-control/delegate-role-assignments-examples#example-allow-most-roles-but-dont-allow-others-to-assign-roles).

Deployment can gain additional IAM authority within enrolled groups through
the workload identities and permissions it manages. For example, a preexisting
custom role may permit role assignments inside an enrolled group. Deployment
can assign that role to a runtime identity it controls. That identity can
then grant additional IAM permissions to Deployment within the group.
The role-content Policy checks definition writes and leaves existing roles
available for assignment. Blocking direct grants of built-in administrator
roles still permits this indirect path.

Treat Deployment as a privileged administrator within enrolled groups.
The controls limit direct operations without setting a general permissions
ceiling. The bootstrap delegates no administration of protected bootstrap
resources or unapproved groups.

## Human access and customer governance

A protected support identity or PIM setting does not establish an independent
human-approval boundary when workload administration can create equivalent
access. The planned support profiles must be qualified against this effective
authority before any such approval guarantee is offered.

Customers retain directory, subscription-governance, and independent recovery
authority. Existing customer Policy, locks, and retention settings must permit
the supported deployment operations. None should be presented as a universal
barrier to workload data changes, privileged sessions, or all destructive actions.

## Changes to the boundary

New workload services or integrations can require broader permissions. Changes
to customer-owned bootstrap grants require customer review and application.
Deployment manages runtime IAM changes within enrolled scopes as part of
ordinary releases.
