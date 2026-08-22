# SCOPE — terraform-azurerm-service-fabric-cluster

## Design intent
Manages a classic (non-managed) Azure Service Fabric cluster as a single owned unit. The one resource
`azurerm_service_fabric_cluster` is named `this`. Secure by default: the module enforces an HTTPS
management endpoint, defaults the cluster to production-grade `Silver` reliability, defaults the runtime to
`Automatic` upgrades, requires exactly one primary node type, and accepts certificate and client-auth
material as thumbprints/metadata only — never key material. This is a standalone primitive; cross-cutting
concerns (the node VM scale sets, load balancer, virtual network, diagnostics, private endpoints, RBAC) are
owned by sibling modules and consumed here by `id` or by reference value.

## In scope
- `azurerm_service_fabric_cluster` — a single resource named `this` (the keystone).

## Out of scope / consumed by reference
- The node-type VM scale sets, load balancer, and public IP that host the cluster — owned by their own
  compute/networking modules; this module defines the `node_type` topology the VMSS must join.
- The virtual network and subnets the nodes live in — owned by `terraform-azurerm-virtual-network`;
  consumed as address data, not created here.
- The X.509 cluster/client certificates — provisioned out of band (for example a Key Vault-backed
  certificate installed on the node VMSS); this module consumes only thumbprints and store metadata.
- The diagnostics storage account — owned by `terraform-azurerm-storage-account`; consumed as endpoint
  values in `diagnostics_config`.
- Diagnostic settings, private endpoints, and role assignments — owned by their own modules; they consume
  this module's `id`.

## Consumes
| Input | Type | Source module |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` (`name`) |
| `location` | `string` | caller / `terraform-azurerm-resource-group` (`location`) |
| `certificate.thumbprint` | `string` | `terraform-azurerm-key-vault` (certificate thumbprint, out of band) |
| `diagnostics_config.*` | `string` | `terraform-azurerm-storage-account` (endpoints) |
| `azure_active_directory.*` | `string` | caller's Entra tenant / app registrations |

## 🔑 Required Azure RBAC Roles / Permissions
- A role that can create and manage the cluster resource at the target resource group — least privilege is a
  custom role granting `Microsoft.ServiceFabric/clusters/*` (read, write, delete) plus
  `Microsoft.Resources/subscriptions/resourceGroups/read`, scoped to the resource group. The built-in
  `Contributor` role also suffices where a custom role is not warranted.
- Note: joining node VM scale sets to the cluster and managing the surrounding network/load balancer are
  performed by the compute/networking modules and require their own roles (for example `Network Contributor`
  and `Virtual Machine Contributor`); those are out of scope for this module.

## Azure Prerequisites
- An existing resource group in a supported US Azure region.
- The `Microsoft.ServiceFabric` resource provider registered on the target subscription.
- A secure cluster requires an X.509 certificate installed on the node VM scale sets (for example sourced
  from Key Vault) and referenced here by thumbprint; provision it out of band before apply.
- Availability-zone spanning (`node_type.multiple_availability_zones`) requires a region that offers
  availability zones.
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; the module
  declares none of these.

## Emits
| Output | Description | Consumed by |
|---|---|---|
| `id` | `azurerm_service_fabric_cluster` Resource ID (first) | diagnostics, private endpoints, role assignments |
| `name` | Cluster name | diagnostics / tagging conventions |
| `location` | Azure region, in the canonical form Azure uses. | compositions placing dependent resources |
| `cluster_endpoint` | Azure-computed cluster endpoint | operators / documentation |
| `management_endpoint` | Configured management endpoint (Service Fabric Explorer) | operators |
| `reliability_level` | Effective reliability tier | documentation / policy checks |
| `upgrade_mode` | Effective runtime upgrade mode | documentation |
| `node_type_names` | Map of node-type key => name | downstream compute wiring |

> No plaintext secret is emitted; any unavoidable secret output would be marked `sensitive = true`.

## Provider gotchas
- `name`, `resource_group_name`, `location`, `management_endpoint`, and `vm_image` are force-new — changing
  any one replaces the cluster (confirmed against the live provider schema).
- `reliability_level` is not force-new, but changing it drives a cluster reconfiguration/upgrade rather than
  an in-place no-op; scale the primary node type's `instance_count` to match the tier (Silver needs at
  least five primary instances).
- A cluster is created secure or insecure at birth: an unsecured cluster cannot be secured later. This
  module enforces an `https://` management endpoint so the insecure path is not taken by accident; supply a
  `certificate` (or `certificate_common_names`) to complete the secure configuration.
- `upgrade_mode = "Manual"` requires a pinned `cluster_code_version`; under `"Automatic"` (the default)
  leave `cluster_code_version` null and let Azure manage it.
- `node_type` is a set of repeating blocks: exactly one node type is primary, and the primary node type's
  reliability/durability constrains system-service placement. Changing `node_type.reverse_proxy_endpoint_port`
  triggers a cluster upgrade rather than a replacement.
- The provider will not initialize without a caller-side `features {}` block; that belongs to the root
  module, not here.

## Design decisions
- Per this module suite's single-primary-resource convention, the resource is named `this`.
- Per this suite's secure-by-default convention, the empty-relaxation call produces the hardened cluster:
  HTTPS management endpoint, `Silver` reliability, `Automatic` upgrades, exactly one primary node type, and
  certificate/client-auth material accepted as metadata only. Each relaxation is an explicit caller opt-out.
- Per this suite's typed-contract convention, `node_type`, the certificate blocks, client authorizations,
  `fabric_settings`, and `upgrade_policy` are deeply-typed `object()` schemas; repeating blocks are keyed
  maps so adding or removing one entry never re-indexes the rest.
- These are this module suite's conventions; all argument facts are confirmed against the live provider
  schema.
