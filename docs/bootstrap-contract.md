# Application license bootstrap contract

This contract extends regional onboarding for the customer-owned license path.
The regional IAM bootstrap remains independently versioned and owned. This v2
infrastructure module does not create or modify its Deployment identity,
federation, state store, protected bootstrap group or human support permissions.

## Before infrastructure apply

The customer setup creates or selects an RBAC-enabled application vault in the
enrolled workload scope and populates its license secret. Keep the application
vault dedicated to that deployment and protected bootstrap credentials in their
own scope.

Customer setup supplies this non-secret per-deployment binding alongside the
existing workload enrollment.

| Field | Consuming module input | Requirement |
| --- | --- | --- |
| Application vault ARM ID | `key_vault_id` | In the enrolled tenant, subscription and workload scope |
| License secret name | `existing_brainstore_license_key_secret_name` | Present and populated in that vault before the installer runs |
| License version or rotation marker | `brainstore_license_key_revision` | Change when refreshing the license. Contains no license value |
| Key Vault private DNS zone ARM ID | `sandbox_vault_private_dns_zone_id` | Required with an existing vault and Loop. Link it to the shared VNet before the Loop installer runs |

Both clusters use the same VNet. The Loop installer needs private DNS for the
PKI vault during infrastructure apply. When supplying an existing application
vault, also provide a `privatelink.vaultcore.azure.net` zone. The
[default example](../examples/default/main.tf) links it to the new VNet and
passes the zone ID through the link so the PKI endpoint waits for it. Grant
the caller permission to create the link and associate the endpoint with the
zone. If a network owner already links the VNet, omit the example link and
pass the linked zone ID directly. The sandbox's own DNS link covers worker
discovery only.

The infrastructure module leaves an existing application vault's networking
unchanged. Review that networking in the consuming root. Standard AWS-hosted
executors need authenticated access to the application vault's public
HTTPS endpoint for other Terraform-managed secrets and keys. Optional firewall
allowlists must admit the executor. Supplying an existing license does not
remove that dependency.

Verify the installer and application can reach the supplied vault. If it uses
Private Link, its owner must provide a reachable endpoint and DNS record in
the linked zone. The Loop PKI vault keeps its own private endpoint.

## Access and execution

The Deployment principal already needs application-vault data access to manage
connection secrets and encryption keys. Customer setup must grant that access
on a supplied vault. This change adds no directory permission or broader
Deployment grant. The module grants its installer `Key Vault Secrets User`
only on the referenced license secret. Existing application workload grants
remain unchanged.

Registration must verify binding fields against the reserved deployment before
passing them into Terraform. Do not accept an arbitrary caller-supplied vault
or replace a verified license binding silently. Keep license values out of
registration, Terraform variables on the customer-owned path, workflow history,
plan artifacts, evidence and logs. Terraform does not look up the external value.
Installation fails on a missing, disabled or unreadable secret. Do not perform an
import as a routine onboarding step.

## Ownership and rotation

The customer process owns license writes and vault retention. Infrastructure
owns the installer and its scoped grant. The application stage consumes the
`application_key_vault` output and refreshes CSI consumers. Bind license changes
to an authorized deployment operation, update the revision, rerun infrastructure,
then roll application consumers after verifying synchronization. See
[licensing](licensing.md) and [PostgreSQL initialization](postgresql-initialization.md).

The regional bootstrap and managed registration schema need to carry
these fields when this profile is integrated. This PR defines the infrastructure
contract and runnable example. It does not change the independently developed
registration implementation or assume those fields already exist there.
