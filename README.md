# ☁️ Azure **Service Fabric Cluster** Terraform Module

> A classic (non-managed) Azure Service Fabric cluster authored to a security-conscious baseline, targeting `hashicorp/azurerm ~> 4.0`. The empty-relaxation call yields a hardened cluster; every downgrade is an explicit opt-out.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D%201.12.0-7B42BC?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![azurerm](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure&logoColor=white)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![Type](https://img.shields.io/badge/type-standalone-8957E5)](#)
[![Resources](https://img.shields.io/badge/1%20resource%20%C2%B7%2018%20blocks-2E7D32)](#)

---

## 🧩 Overview

This module manages a single classic **Azure Service Fabric cluster** (`azurerm_service_fabric_cluster`):

- 🏗️ Defines the cluster's **node-type topology** as a keyed map — instance counts, endpoint ports, durability, availability-zone spanning, application/ephemeral port ranges, capacities, and placement properties.
- 🔐 Secures the cluster with an **X.509 certificate** (by thumbprint or common name) and **Microsoft Entra ID** client authentication, plus per-client certificate authorizations (admin vs read-only).
- 🌐 Enforces an **HTTPS management endpoint** so an unsecured cluster is never created by accident.
- 🧭 Defaults to **`Silver` reliability** (production-grade) and **`Automatic` runtime upgrades**.
- ⚙️ Exposes **fabric settings**, a full **upgrade policy** (health + delta-health), **reverse-proxy** certificates, **diagnostics** wiring, and **add-on features** — all optional and off by default.

> 💡 **Why it matters:** A Service Fabric cluster is created secure or insecure *at birth* — an unsecured cluster cannot be secured later. This module makes the secure posture the path of least resistance: a caller who does nothing extra gets an HTTPS endpoint, a production reliability tier, and a single well-defined primary node type, and must type the opt-out to weaken any of it.

## ❤️ Support this project

If this module saves you time, please consider supporting its continued development:

- ⭐ **Star** the repository to help others find it.
- 🤝 **Connect on LinkedIn:** [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

---

## 🗺️ Where this fits in the family

```mermaid
flowchart LR
  rg["terraform-azurerm-resource-group"]
  vnet["terraform-azurerm-virtual-network"]
  kv["terraform-azurerm-key-vault"]
  sa["terraform-azurerm-storage-account"]
  sfc["terraform-azurerm-service-fabric-cluster"]
  target["azurerm_service_fabric_cluster.this"]
  diag["terraform-azurerm-monitor-diagnostic-setting"]

  rg -->|"resource_group_name + location"| sfc
  vnet -->|"subnet ids host the node VMSS"| sfc
  kv -->|"certificate thumbprint (out of band)"| sfc
  sa -->|"diagnostics_config endpoints"| sfc
  sfc -->|"creates"| target
  target -->|"id consumed by"| diag

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#002a4a,color:#fff;
  classDef sibling fill:#eef3f8,stroke:#b7c6d6,color:#1b2a3a;

  class sfc me;
  class target keystone;
  class rg,vnet,kv,sa,diag sibling;
```

## 🧬 What this module builds

```mermaid
flowchart TB
  subgraph inputs["Inputs"]
    id_core["name / resource_group_name / location / vm_image"]
    id_mgmt["management_endpoint (https)"]
    id_nodes["node_type map (>= 1, one primary)"]
    id_sec["certificate + azure_active_directory"]
  end

  this["azurerm_service_fabric_cluster.this"]

  subgraph runtime["What Azure provisions"]
    vmss["node-type VM scale sets"]
    lb["load balancer + public/management endpoints"]
    vnet["subnet in a virtual network"]
  end

  subgraph outputs["Outputs"]
    out_id["id"]
    out_name["name"]
    out_ep["cluster_endpoint"]
  end

  id_core -->|"identity + OS image"| this
  id_mgmt -->|"TLS management endpoint"| this
  id_nodes -->|"dynamic node_type blocks"| this
  id_sec -->|"certificate + Entra client auth"| this

  this -->|"deploys"| vmss
  vmss -->|"fronted by"| lb
  vmss -->|"joined to"| vnet

  this -->|"emits"| out_id
  this -->|"emits"| out_name
  this -->|"emits"| out_ep

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#002a4a,color:#fff;
  classDef neutral fill:#eef3f8,stroke:#b7c6d6,color:#1b2a3a;

  class this keystone;
  class id_core,id_mgmt,id_nodes,id_sec,vmss,lb,vnet,out_id,out_name,out_ep neutral;
```

**Resource inventory:** one keystone resource, `azurerm_service_fabric_cluster.this`, rendered through 18 `dynamic` blocks (`node_type` and its `application_ports` / `ephemeral_ports`; `azure_active_directory`; `certificate`; `certificate_common_names` / `common_names`; `reverse_proxy_certificate`; `reverse_proxy_certificate_common_names` / `common_names`; `client_certificate_thumbprint`; `client_certificate_common_name`; `diagnostics_config`; `fabric_settings`; `upgrade_policy` and its `delta_health_policy` / `health_policy`; `timeouts`).

---

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform | `>= 1.12.0` |
| Provider | `hashicorp/azurerm` pinned `~> 4.0` |
| Provider block | **None in this module** — the caller configures `provider "azurerm" { features {} }`, auth, and subscription |

**Schema notes that bite** (verified against the live provider schema):

- `name`, `resource_group_name`, `location`, `management_endpoint`, and `vm_image` are **force-new** — changing any one replaces the cluster.
- `reliability_level` is **not** force-new, but changing it drives a cluster reconfiguration/upgrade; scale the primary node type's `instance_count` to match (Silver needs at least five primary instances).
- A cluster is secure or insecure **at creation** and cannot be converted afterward; this module enforces an `https://` management endpoint to keep the secure path the default.
- `upgrade_mode = "Manual"` requires a pinned `cluster_code_version`; under `"Automatic"` (default) leave it null and Azure manages the runtime version.
- Exactly one `node_type` may be primary; `node_type.durability_level` defaults to `Bronze` in the provider (this module keeps that default but validates the legal set).
- Changing `node_type.reverse_proxy_endpoint_port` triggers a cluster upgrade rather than a replacement.
- The classic cluster resource exposes **no `identity {}` block** — managed identity is a feature of the separate managed-cluster resource type, so it is intentionally absent here.

---

## 🔑 Required Azure RBAC Roles / Permissions

- A role that can create and manage the cluster resource at the target resource group — least privilege is a custom role granting `Microsoft.ServiceFabric/clusters/*` (read, write, delete) plus `Microsoft.Resources/subscriptions/resourceGroups/read`, scoped to the resource group. The built-in **Contributor** role also suffices where a custom role is not warranted.
- Joining node VM scale sets to the cluster and managing the surrounding network / load balancer are performed by the compute and networking modules and require their own roles (for example **Network Contributor** and **Virtual Machine Contributor**); those are out of scope for this module.

## Azure Prerequisites

- An existing resource group in a supported US Azure region.
- The `Microsoft.ServiceFabric` resource provider registered on the target subscription.
- A secure cluster requires an X.509 certificate installed on the node VM scale sets (for example sourced from Key Vault) and referenced here by thumbprint — provision it out of band before apply.
- Availability-zone spanning (`node_type.multiple_availability_zones`) requires a region that offers availability zones.
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; the module declares none of these.

---

## 📁 Module Structure

```
terraform-azurerm-service-fabric-cluster/
├── providers.tf     # required_version >= 1.12.0; azurerm ~> 4.0; no provider block
├── variables.tf     # deeply-typed object() schemas + tags/timeouts tail
├── main.tf          # keystone azurerm_service_fabric_cluster.this; dynamic + try()
├── outputs.tf       # id first, then name, cluster_endpoint, and cluster metadata
├── README.md        # this document
├── SCOPE.md         # the cross-module contract
├── LICENSE          # MIT, Copyright (c) 2026 Casey Wood
└── .gitignore       # canonical library ignore set
```

---

## ⚙️ Quick Start

```hcl
# The caller configures the provider, auth, and the mandatory features {} block.
provider "azurerm" {
  features {}
}

module "service_fabric_cluster" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-service-fabric-cluster.git?ref=v1.0.0"

  name                = "sf-platform-prod"
  resource_group_name = "rg-platform-prod"
  location            = "eastus"
  vm_image            = "Windows"
  management_endpoint = "https://sf-platform-prod.eastus.cloudapp.azure.com:19080"

  certificate = {
    thumbprint      = "0123456789ABCDEF0123456789ABCDEF01234567"
    x509_store_name = "My"
  }

  node_type = {
    primary = {
      name                 = "primary"
      instance_count       = 5
      is_primary           = true
      client_endpoint_port = 19000
      http_endpoint_port   = 19080
      durability_level     = "Silver"
    }
  }

  tags = {
    environment = "prod"
    workload    = "platform"
  }
}
```

> ℹ️ `reliability_level` defaults to `Silver` and `upgrade_mode` to `Automatic`, so the call above is already production-shaped. Pin `?ref=v1.0.0` — never a branch.

---

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` (`name`) |
| `location` | `string` | caller / `terraform-azurerm-resource-group` (`location`) |
| `certificate.thumbprint` | `string` | `terraform-azurerm-key-vault` (certificate thumbprint, out of band) |
| `diagnostics_config.*` | `string` | `terraform-azurerm-storage-account` (endpoints) |
| `azure_active_directory.*` | `string` | caller's Entra tenant / app registrations |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | Cluster Resource ID (first) | diagnostics, private endpoints, role assignments |
| `name` | Cluster name | diagnostics / tagging |
| `cluster_endpoint` | Azure-computed cluster endpoint | operators / documentation |
| `management_endpoint` | Configured management endpoint | operators |
| `reliability_level` | Effective reliability tier | documentation / policy checks |
| `upgrade_mode` | Effective runtime upgrade mode | documentation |
| `node_type_names` | Map of node-type key => name | downstream compute wiring |

---

## 📚 Example Library

<details><summary><strong>1 · Minimal secure cluster</strong></summary>

The smallest production-shaped call: one primary node type at Silver durability, HTTPS endpoint, and a cluster certificate.

```hcl
module "sfc" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-service-fabric-cluster.git?ref=v1.0.0"

  name                = "sf-core"
  resource_group_name = "rg-core"
  location            = "eastus2"
  vm_image            = "Windows"
  management_endpoint = "https://sf-core.eastus2.cloudapp.azure.com:19080"

  certificate = {
    thumbprint      = "0123456789ABCDEF0123456789ABCDEF01234567"
    x509_store_name = "My"
  }

  node_type = {
    primary = {
      name                 = "primary"
      instance_count       = 5
      is_primary           = true
      client_endpoint_port = 19000
      http_endpoint_port   = 19080
      durability_level     = "Silver"
    }
  }
}
```

> 🔒 `Silver` reliability requires at least five primary instances so seed-node quorum survives node loss.

</details>

<details><summary><strong>2 · Certificate secured by primary + secondary thumbprint</strong></summary>

Supply a secondary thumbprint to enable zero-downtime certificate rollover.

```hcl
  certificate = {
    thumbprint           = "0123456789ABCDEF0123456789ABCDEF01234567"
    thumbprint_secondary = "89ABCDEF0123456789ABCDEF0123456789ABCDEF"
    x509_store_name      = "My"
  }
```

> 💡 Metadata only — the module never accepts or emits certificate key material. Install the certificate on the node VM scale sets out of band (for example from Key Vault).

</details>

<details><summary><strong>3 · Microsoft Entra ID client authentication</strong></summary>

Govern human operator access through Entra identities rather than distributed thumbprints.

```hcl
  azure_active_directory = {
    tenant_id              = "00000000-0000-0000-0000-000000000000"
    cluster_application_id = "11111111-1111-1111-1111-111111111111"
    client_application_id  = "22222222-2222-2222-2222-222222222222"
  }
```

> 🔒 Entra client auth is preferred for human operators; keep certificate client auth for service-to-service callers.

</details>

<details><summary><strong>4 · Client certificate authorizations (admin vs read-only)</strong></summary>

Authorize specific client certificates and grant admin rights sparingly.

```hcl
  client_certificate_thumbprint = {
    ops_admin = {
      thumbprint = "AAAA1111BBBB2222CCCC3333DDDD4444EEEE5555"
      is_admin   = true
    }
    dashboard = {
      thumbprint = "FFFF6666AAAA7777BBBB8888CCCC9999DDDD0000"
      is_admin   = false
    }
  }
```

> ⚠️ Every `is_admin = true` client can reconfigure the cluster. Default new clients to `false`.

</details>

<details><summary><strong>5 · Secure the cluster by certificate common name</strong></summary>

Use common-name binding when certificates rotate frequently under a stable subject.

```hcl
  certificate_common_names = {
    x509_store_name = "My"
    common_names = {
      primary = {
        certificate_common_name       = "sf-core.contoso.com"
        certificate_issuer_thumbprint = "1234ABCD5678EF901234ABCD5678EF901234ABCD"
      }
    }
  }
```

> ℹ️ `certificate_common_names` is an alternative to `certificate`; pin the issuer thumbprint to constrain which CA is trusted.

</details>

<details><summary><strong>6 · Multiple node types (primary + stateless secondary)</strong></summary>

Add a secondary, stateless node type for application workloads alongside the primary.

```hcl
  node_type = {
    primary = {
      name                 = "primary"
      instance_count       = 5
      is_primary           = true
      client_endpoint_port = 19000
      http_endpoint_port   = 19080
      durability_level     = "Silver"
    }
    workers = {
      name                 = "workers"
      instance_count       = 3
      is_primary           = false
      is_stateless         = true
      client_endpoint_port = 19000
      http_endpoint_port   = 19080
      durability_level     = "Bronze"
    }
  }
```

> 🔒 The module validates that exactly one node type sets `is_primary = true`.

</details>

<details><summary><strong>7 · Availability zones + zonal upgrade behavior</strong></summary>

Span the node type across zones and upgrade one zone at a time.

```hcl
  service_fabric_zonal_upgrade_mode = "Hierarchical"
  vmss_zonal_upgrade_mode           = "Hierarchical"

  node_type = {
    primary = {
      name                        = "primary"
      instance_count              = 5
      is_primary                  = true
      client_endpoint_port        = 19000
      http_endpoint_port          = 19080
      durability_level            = "Silver"
      multiple_availability_zones = true
    }
  }
```

> ⚠️ Availability-zone spanning requires a region that offers zones. `Hierarchical` upgrades are safer for zone-redundant clusters than `Parallel`.

</details>

<details><summary><strong>8 · Fabric settings (Security + Reliability sections)</strong></summary>

Tune the cluster manifest through named settings sections.

```hcl
  fabric_settings = {
    security = {
      name = "Security"
      parameters = {
        ClusterProtectionLevel = "EncryptAndSign"
      }
    }
    reliability = {
      name = "ReliableStateProvider"
      parameters = {
        WriteStatusPolicy = "AllowWrite"
      }
    }
  }
```

> 🔒 `ClusterProtectionLevel = "EncryptAndSign"` is the strongest node-to-node protection level.

</details>

<details><summary><strong>9 · Manual upgrade mode with a pinned runtime version</strong></summary>

Take control of runtime upgrades by pinning the code version.

```hcl
  upgrade_mode         = "Manual"
  cluster_code_version = "10.1.1951.9590"
```

> ⚠️ Under `Manual` you own upgrade cadence and must keep `cluster_code_version` on a supported release. The default `Automatic` mode lets Azure manage this.

</details>

<details><summary><strong>10 · Reverse proxy certificate + reverse-proxy port</strong></summary>

Enable and secure the Service Fabric reverse proxy.

```hcl
  reverse_proxy_certificate = {
    thumbprint      = "9999AAAA8888BBBB7777CCCC6666DDDD5555EEEE"
    x509_store_name = "My"
  }

  node_type = {
    primary = {
      name                        = "primary"
      instance_count              = 5
      is_primary                  = true
      client_endpoint_port        = 19000
      http_endpoint_port          = 19080
      durability_level            = "Silver"
      reverse_proxy_endpoint_port = 19081
    }
  }
```

> ℹ️ Changing `reverse_proxy_endpoint_port` later triggers a cluster upgrade rather than a replacement.

</details>

<details><summary><strong>11 · Diagnostics wired to a storage account</strong></summary>

Send cluster telemetry to an existing diagnostics storage account.

```hcl
  diagnostics_config = {
    storage_account_name       = "stsfdiagprod"
    protected_account_key_name = "StorageAccountKey1"
    blob_endpoint              = "https://stsfdiagprod.blob.core.windows.net/"
    queue_endpoint             = "https://stsfdiagprod.queue.core.windows.net/"
    table_endpoint             = "https://stsfdiagprod.table.core.windows.net/"
  }
```

> 💡 The protected account key is resolved from the storage account by the platform; this module stores only endpoint and key-name metadata.

</details>

<details><summary><strong>12 · Upgrade policy with health and delta-health thresholds</strong></summary>

Constrain how much unhealthiness an upgrade tolerates.

```hcl
  upgrade_policy = {
    force_restart_enabled        = false
    health_check_stable_duration = "00:02:00"
    health_check_retry_timeout   = "00:10:00"
    upgrade_timeout              = "02:00:00"

    health_policy = {
      max_unhealthy_applications_percent = 0
      max_unhealthy_nodes_percent        = 0
    }
    delta_health_policy = {
      max_delta_unhealthy_applications_percent         = 0
      max_delta_unhealthy_nodes_percent                = 0
      max_upgrade_domain_delta_unhealthy_nodes_percent = 0
    }
  }
```

> 🔒 Zero-tolerance health thresholds halt an upgrade at the first sign of regression.

</details>

<details><summary><strong>13 · Add-on features</strong></summary>

Opt into optional cluster capabilities only where a workload needs them.

```hcl
  add_on_features = ["DnsService", "RepairManager", "BackupRestoreService"]
```

> 💡 The default is an empty set — the cluster ships with the minimal feature surface.

</details>

<details><summary><strong>14 · Placement properties and capacities at scale</strong></summary>

Drive service placement with per-node-type capacities and placement tags.

```hcl
  node_type = {
    for k in ["primary", "memory", "compute"] : k => {
      name                 = k
      instance_count       = k == "primary" ? 5 : 3
      is_primary           = k == "primary"
      client_endpoint_port = 19000
      http_endpoint_port   = 19080
      durability_level     = k == "primary" ? "Silver" : "Bronze"
      capacities = {
        Memory = k == "memory" ? "8192" : "2048"
      }
      placement_properties = {
        NodeClass = k
      }
    }
  }
```

> ℹ️ Because `node_type` is a keyed map, adding or removing one node type never re-indexes the rest.

</details>

<details><summary><strong>15 · 🏗️ End-to-end composition</strong></summary>

Wire a resource group, a Key Vault-sourced certificate, and a virtual network into the cluster.

```hcl
provider "azurerm" {
  features {}
}

module "rg" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"
  name     = "rg-sf-prod"
  location = "eastus"
}

module "network" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-virtual-network.git?ref=v1.0.0"
  name                = "vnet-sf-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  address_space       = ["10.40.0.0/16"]

  subnets = {
    nodes = {
      name             = "snet-sf-nodes"
      address_prefixes = ["10.40.1.0/24"]
    }
  }
}

# Key Vault holds the cluster certificate; its thumbprint is provisioned out of band
# and installed on the node VM scale sets. Only the thumbprint is passed here.
module "key_vault" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-key-vault.git?ref=v1.0.0"
  name                = "kv-sf-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  tenant_id           = "00000000-0000-0000-0000-000000000000"
}

module "service_fabric_cluster" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-service-fabric-cluster.git?ref=v1.0.0"

  name                = "sf-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  vm_image            = "Windows"
  management_endpoint = "https://sf-prod.eastus.cloudapp.azure.com:19080"

  certificate = {
    thumbprint      = var.cluster_certificate_thumbprint # from the Key Vault certificate, out of band
    x509_store_name = "My"
  }

  azure_active_directory = {
    tenant_id              = "00000000-0000-0000-0000-000000000000"
    cluster_application_id = "11111111-1111-1111-1111-111111111111"
    client_application_id  = "22222222-2222-2222-2222-222222222222"
  }

  node_type = {
    primary = {
      name                        = "primary"
      instance_count              = 5
      is_primary                  = true
      client_endpoint_port        = 19000
      http_endpoint_port          = 19080
      durability_level            = "Silver"
      multiple_availability_zones = true
    }
  }

  tags = {
    environment = "prod"
    subnet_id   = module.network.subnet_ids["nodes"]
  }
}
```

> 🔒 The certificate thumbprint flows in as a value, not key material — the Key Vault module owns the certificate lifecycle, and the node VMSS installs it out of band.

</details>

---

## 📥 Inputs

**Identity & required core:** `name`, `resource_group_name`, `location`, `management_endpoint` (HTTPS-enforced), `vm_image` (`Windows` | `Linux`), `node_type` (keyed map, at least one, exactly one primary).

**Cluster behavior (secure defaults):** `reliability_level` (default `Silver`), `upgrade_mode` (default `Automatic`), `cluster_code_version`, `add_on_features`, `service_fabric_zonal_upgrade_mode`, `vmss_zonal_upgrade_mode`.

**Security:** `azure_active_directory`, `certificate`, `certificate_common_names`, `reverse_proxy_certificate`, `reverse_proxy_certificate_common_names`, `client_certificate_thumbprint`, `client_certificate_common_name`.

**Operational:** `diagnostics_config`, `fabric_settings`, `upgrade_policy`.

**Universal tail:** `tags`, `timeouts`.

<details><summary><strong>Full object() schemas</strong></summary>

```hcl
name                = string # force-new
resource_group_name = string # force-new
location            = string # force-new
management_endpoint = string # force-new; must start with https://
vm_image            = string # force-new; Windows | Linux

node_type = map(object({
  name                        = string
  instance_count              = number
  is_primary                  = bool
  client_endpoint_port        = number
  http_endpoint_port          = number
  durability_level            = optional(string, "Bronze") # Bronze | Silver | Gold
  is_stateless                = optional(bool)
  multiple_availability_zones = optional(bool)
  reverse_proxy_endpoint_port = optional(number)
  capacities                  = optional(map(string))
  placement_properties        = optional(map(string))
  application_ports           = optional(object({ start_port = number, end_port = number }))
  ephemeral_ports             = optional(object({ start_port = number, end_port = number }))
}))

reliability_level                 = optional(string, "Silver")     # None | Bronze | Silver | Gold | Platinum
upgrade_mode                      = optional(string, "Automatic")  # Automatic | Manual
cluster_code_version              = optional(string)               # required when upgrade_mode = "Manual"
add_on_features                   = optional(set(string), [])
service_fabric_zonal_upgrade_mode = optional(string)               # Hierarchical | Parallel
vmss_zonal_upgrade_mode           = optional(string)               # Hierarchical | Parallel

azure_active_directory = optional(object({
  tenant_id              = string
  cluster_application_id = string
  client_application_id  = string
}))

certificate = optional(object({
  thumbprint           = string
  thumbprint_secondary = optional(string)
  x509_store_name      = string
}))

certificate_common_names = optional(object({
  x509_store_name = string
  common_names = map(object({
    certificate_common_name       = string
    certificate_issuer_thumbprint = optional(string)
  }))
}))

reverse_proxy_certificate              = optional(object({ thumbprint = string, thumbprint_secondary = optional(string), x509_store_name = string }))
reverse_proxy_certificate_common_names = optional(object({ x509_store_name = string, common_names = map(object({ certificate_common_name = string, certificate_issuer_thumbprint = optional(string) })) }))

client_certificate_thumbprint  = map(object({ thumbprint = string, is_admin = bool }))
client_certificate_common_name = map(object({ common_name = string, is_admin = bool, issuer_thumbprint = optional(string) }))

diagnostics_config = optional(object({
  storage_account_name       = string
  protected_account_key_name = string
  blob_endpoint              = string
  queue_endpoint             = string
  table_endpoint             = string
}))

fabric_settings = map(object({ name = string, parameters = optional(map(string)) }))

upgrade_policy = optional(object({
  force_restart_enabled             = optional(bool)
  health_check_retry_timeout        = optional(string)
  health_check_stable_duration      = optional(string)
  health_check_wait_duration        = optional(string)
  upgrade_domain_timeout            = optional(string)
  upgrade_replica_set_check_timeout = optional(string)
  upgrade_timeout                   = optional(string)
  delta_health_policy = optional(object({
    max_delta_unhealthy_applications_percent         = optional(number)
    max_delta_unhealthy_nodes_percent                = optional(number)
    max_upgrade_domain_delta_unhealthy_nodes_percent = optional(number)
  }))
  health_policy = optional(object({
    max_unhealthy_applications_percent = optional(number)
    max_unhealthy_nodes_percent        = optional(number)
  }))
}))

tags     = optional(map(string), {})
timeouts = optional(object({ create = optional(string), read = optional(string), update = optional(string), delete = optional(string) }))
```

</details>

---

## 🧾 Outputs

| Output | Description | Notes |
|---|---|---|
| `id` | Cluster Resource ID | emitted first |
| `name` | Cluster name | |
| `location` | Azure region, in the canonical form Azure uses. | Read from the resource, not `var.location`. |
| `cluster_endpoint` | Azure-computed cluster endpoint | computed at apply |
| `management_endpoint` | Configured management endpoint | |
| `reliability_level` | Effective reliability tier | |
| `upgrade_mode` | Effective runtime upgrade mode | |
| `node_type_names` | Map of node-type key => name | |

> No output carries secret material; there is no plaintext-secret output to flag.

---

## 🧠 Architecture Notes

- **Force-new identity fields.** `name`, `resource_group_name`, `location`, `management_endpoint`, and `vm_image` are immutable — Terraform replaces the cluster if any of them changes. Treat them as fixed for the life of the cluster.
- **Secure-at-birth.** A cluster cannot be converted from insecure to secure after creation. This module enforces an `https://` management endpoint and surfaces the certificate + Entra hooks prominently so the secure configuration is the natural one.
- **Exactly one primary.** `node_type` is a set of repeating blocks; a `validation {}` block requires precisely one entry with `is_primary = true`, catching a common misconfiguration at plan time rather than deep in an apply.
- **Reliability vs instance count.** `reliability_level` is changeable but drives a cluster upgrade; the primary node type must carry enough instances for the tier (Silver ≥ 5). The module keeps these decoupled so you can scale instances and reliability deliberately.
- **`for_each` key stability.** Every repeating block (`node_type`, `fabric_settings`, client authorizations, certificate common names) is a keyed map. Adding or removing one entry never re-indexes the others.
- **Total renderer.** Every optional field is guarded with `try(x, null)` and every optional/repeating block is a `dynamic` block, so an omitted input renders as absent rather than as an error.
- **No `identity {}`.** The classic cluster resource has no managed-identity block; that capability belongs to the separate managed-cluster resource type and is intentionally not modeled here.
- **`features {}` dependence.** The module carries no `provider {}` block; the caller's root module must supply `provider "azurerm" { features {} }` or Terraform will not initialize.

---

## 🧱 Design Principles

| Concern | Secure default (this module) | Opt-out (caller types it) |
|---|---|---|
| Management endpoint scheme | `https://` enforced by validation | not offered — the insecure scheme is rejected |
| Cluster reliability | `reliability_level = "Silver"` (production-grade) | set `Bronze` / `None` for non-production |
| Runtime upgrades | `upgrade_mode = "Automatic"` (Azure-managed) | set `"Manual"` + pin `cluster_code_version` |
| Primary node type | exactly one required, validated | — (structural requirement) |
| Node durability | `durability_level = "Bronze"` default; Silver+ documented for primary | set per node type |
| Add-on features | none (`[]`) — minimal surface | list only what a workload needs |
| Certificate / client material | thumbprints and metadata only, never key material | — (never accept secrets) |
| Client admin rights | `is_admin` explicit per client | set `true` deliberately, sparingly |
| Secret outputs | none emitted | — |

---

## 🚀 Runbook

```powershell
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the module with `?ref=v1.0.0` — never a branch.
- This library is plan-only during authoring; a human runs `terraform plan` / `apply` from CI against real credentials.
- The caller supplies `provider "azurerm" { features {} }`, auth, and the target subscription.

---

## 🧪 Testing

The offline proof gate is static analysis only — it never contacts Azure:

- `terraform init -backend=false` installs the pinned `azurerm ~> 4.0` provider with no backend.
- `terraform validate` proves the configuration is internally consistent and type-correct against the pinned provider schema — it surfaces every typing mistake the `object()` schemas are designed to catch, including the `node_type` "exactly one primary" and enum validations.
- `terraform fmt -check` enforces canonical formatting.

Only `terraform plan` (run by a human, against real credentials, from CI) exercises the ARM API — for example the runtime requirement that a secure `https://` endpoint has a matching certificate installed on the node VMSS, or that the primary node type has enough instances for the chosen reliability tier.

---

## 💬 Example Output

```console
$ terraform output
id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-sf-prod/providers/Microsoft.ServiceFabric/clusters/sf-prod"
name                = "sf-prod"
cluster_endpoint    = "https://eastus.servicefabric.azure.com/runtime/clusters/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
management_endpoint = "https://sf-prod.eastus.cloudapp.azure.com:19080"
reliability_level   = "Silver"
upgrade_mode        = "Automatic"
node_type_names     = {
  "primary" = "primary"
}
```

---

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `management_endpoint must start with "https://"` at plan | An `http://` or scheme-less endpoint was supplied | Use the HTTPS Service Fabric Explorer URL (port 19080 by convention). |
| `Exactly one node_type must set is_primary = true` | Zero or multiple primary node types | Mark precisely one node type `is_primary = true`. |
| Cluster stuck / unhealthy after apply with a secure endpoint | HTTPS endpoint but no matching certificate installed on the node VMSS | Install the certificate (by thumbprint) on the node scale sets out of band before apply. |
| Plan wants to replace the whole cluster | A force-new field changed (`name`, `resource_group_name`, `location`, `management_endpoint`, `vm_image`) | Revert the change, or accept replacement deliberately. |
| `cluster_code_version` required error | `upgrade_mode = "Manual"` without a pinned version | Pin `cluster_code_version` to a supported release, or use `Automatic`. |
| System services never stabilize | Primary node type has fewer instances than the reliability tier needs | Scale the primary `instance_count` (Silver ≥ 5) to match `reliability_level`. |
| `provider not initialized` / `features` error | Caller root module missing `provider "azurerm" { features {} }` | Add the provider block with `features {}` in the root module. |

---

## 🔗 Related Docs

- Terraform Registry: [`azurerm_service_fabric_cluster`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/service_fabric_cluster)
- Microsoft Learn: [Azure Service Fabric documentation](https://learn.microsoft.com/azure/service-fabric/)
- Microsoft Learn: [Service Fabric cluster security scenarios](https://learn.microsoft.com/azure/service-fabric/service-fabric-cluster-security)
- Sibling modules: `terraform-azurerm-resource-group`, `terraform-azurerm-virtual-network`, `terraform-azurerm-key-vault`, `terraform-azurerm-storage-account`, `terraform-azurerm-monitor-diagnostic-setting`
- This module's `SCOPE.md`

---

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
