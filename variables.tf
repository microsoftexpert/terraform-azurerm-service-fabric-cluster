# -----------------------------------------------------------------------------
# Primary identity
# -----------------------------------------------------------------------------

variable "name" {
  description = <<-EOT
    Name of the Service Fabric cluster. REQUIRED and FORCE-NEW.

        THE PROVIDER APPLIES NO VALIDATOR TO THIS FIELD AT ALL -- no character set, no length bound, no
        pattern. Azure's own rules are enforced during the apply, and this module invents nothing beyond
        what the provider publishes, because a guessed rule would reject names Azure accepts and a failed
        `validation {}` blocks `terraform destroy` as well as apply.

        FORCE-NEW: renaming destroys and recreates the cluster. A Service Fabric cluster is not a single
        resource -- it is a control plane over virtual machine scale sets, load balancers and storage that
        live in your own subscription, and the applications deployed onto it are not managed by Terraform
        at all. The replacement is an empty cluster and every deployed application is gone with the old
        one.
  EOT
  type        = string
}

variable "resource_group_name" {
  description = <<-EOT
    Name of the existing resource group the cluster is created in. This module does
    not create the resource group.
    Immutable: changing this forces replacement of the cluster.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9._()-]{1,90}$", var.resource_group_name)) && !can(regex("[.]$", var.resource_group_name))
    error_message = "resource_group_name must be 1-90 characters of alphanumerics, dashes, underscores, periods and parentheses, and MAY NOT END WITH A PERIOD. That last rule is positional rather than character-set, so a charset check alone accepts `rg-fabric.` and the provider refuses it. All three rules live inside commonschema.ResourceGroupName(), invisible in the binary schema."
  }
}

variable "location" {
  description = <<-EOT
    Azure region for the cluster (e.g. "eastus", "eastus2", "westus2", "centralus").
    Immutable: changing this forces replacement of the cluster.
  EOT
  type        = string
}

# -----------------------------------------------------------------------------
# Required core configuration
# -----------------------------------------------------------------------------

variable "management_endpoint" {
  description = <<-EOT
    HTTPS endpoint clients and tooling use to manage the cluster. REQUIRED and
    FORCE-NEW.

        IT MUST MATCH THE CLUSTER CERTIFICATE'S SUBJECT. The endpoint is where the management API is
        served, and it is presented with the certificate configured through `certificate` or
        `certificate_common_names` -- so a mismatch produces a cluster that deploys successfully and
        cannot be managed, because every client rejects the certificate. Neither this module nor the
        provider can see the certificate's subject, so the mismatch surfaces only when someone tries to
        connect.

        FORCE-NEW: it cannot be changed afterwards, so the DNS name has to be decided before the first
        apply -- and it usually belongs to a public IP or load balancer this module does not create.

        THE PROVIDER APPLIES NO VALIDATOR to it beyond what this module adds; the requirement that it be
        HTTPS is Azure's.
  EOT
  type        = string

  validation {
    condition     = can(regex("^https://", var.management_endpoint))
    error_message = "management_endpoint must start with \"https://\" so the cluster's management endpoint is TLS-protected."
  }
}

variable "vm_image" {
  description = <<-EOT
    Operating-system family of the cluster's nodes: `Windows` or `Linux`. REQUIRED and
    FORCE-NEW.

        IT IS NOT A VM IMAGE REFERENCE DESPITE THE NAME. The argument takes one of two family names, not a
        publisher/offer/SKU triple -- the actual images come from the scale sets this module does not
        create. The name invites the wrong value, and the provider's closed set is what catches it.

        FORCE-NEW, AND THERE IS NO MIGRATION PATH. A cluster cannot change operating-system family; the
        change destroys and recreates it, and every application deployed onto it goes with the old one.

        THE CHOICE CONSTRAINS WHAT CAN RUN ON THE CLUSTER, not just how it is built. Service Fabric
        applications are packaged per platform, so this decides the application format for the life of the
        cluster.
  EOT
  type        = string

  validation {
    condition     = contains(["Windows", "Linux"], var.vm_image)
    error_message = "vm_image must be one of: Windows, Linux."
  }
}

variable "node_type" {
  description = <<-EOT
    Node types making up the cluster, keyed by a stable identifier used for `for_each`.

        EXACTLY ONE MUST SET `is_primary = true`. The primary node type runs the Service Fabric system
        services, and the cluster's `reliability_level` is a minimum node count ON THAT TYPE -- so the two
        arguments are read together, and a `Platinum` level with a small primary produces a cluster that
        deploys and reports itself unhealthy.

        EVERY PORT IS A `PortNumber` IN THE PROVIDER (1 to 65535), including the ports inside
        `application_ports` and `ephemeral_ports`. THE PROVIDER DECLARES NO START-BELOW-END RULE, however,
        so an inverted range is accepted by it and by this module -- it is reported through the
        `port_ranges_that_are_inverted` output rather than refused, because refusing it would invent a
        constraint the provider does not publish and a failed check blocks `terraform destroy`.

        THE EPHEMERAL PORT RANGE MUST BE LARGE ENOUGH AND MUST NOT OVERLAP THE APPLICATION RANGE. Azure
        enforces a minimum span; neither this module nor the provider checks it, and a range that is too
        narrow produces a cluster whose nodes fail to start services under load rather than at deploy time.

        A NODE TYPE MAPS TO A SCALE SET THIS MODULE DOES NOT CREATE. `instance_count` here must agree with
        the scale set's capacity, and nothing reconciles the two.
  EOT
  type = map(object({
    name                        = string
    instance_count              = number
    is_primary                  = bool
    client_endpoint_port        = number
    http_endpoint_port          = number
    durability_level            = optional(string, "Bronze")
    is_stateless                = optional(bool)
    multiple_availability_zones = optional(bool)
    reverse_proxy_endpoint_port = optional(number)
    capacities                  = optional(map(string))
    placement_properties        = optional(map(string))
    application_ports = optional(object({
      start_port = number
      end_port   = number
    }))
    ephemeral_ports = optional(object({
      start_port = number
      end_port   = number
    }))
  }))

  validation {
    condition     = length(var.node_type) >= 1
    error_message = "node_type must contain at least one node type."
  }

  validation {
    condition     = length([for k, v in var.node_type : k if v.is_primary]) == 1
    error_message = "Exactly one node_type must set is_primary = true (Service Fabric supports a single primary node type)."
  }

  validation {
    condition     = alltrue([for k, v in var.node_type : contains(["Bronze", "Silver", "Gold"], v.durability_level)])
    error_message = "Each node_type.durability_level must be one of: Bronze, Silver, Gold."
  }

  validation {
    # EVERY PORT IS `validate.PortNumber` IN THE PROVIDER, so 0 and anything above 65535 are refused.
    # `reverse_proxy_endpoint_port` is optional and therefore nullable; the other two are required by
    # the object type and cannot be null.
    condition = alltrue(flatten([
      for k, n in var.node_type : [
        for p in concat(
          [n.client_endpoint_port, n.http_endpoint_port],
          n.reverse_proxy_endpoint_port == null ? [] : [n.reverse_proxy_endpoint_port],
        ) : p >= 1 && p <= 65535 && floor(p) == p
      ]
    ]))
    error_message = "Every node_type port -- client_endpoint_port, http_endpoint_port and reverse_proxy_endpoint_port -- must be a whole number between 1 and 65535. This mirrors the provider's own PortNumber validator, which fires at terraform validate with no credentials."
  }

  validation {
    condition = alltrue(flatten([
      for k, n in var.node_type : [
        for r in concat(
          n.application_ports == null ? [] : [n.application_ports],
          n.ephemeral_ports == null ? [] : [n.ephemeral_ports],
        ) : r.start_port >= 1 && r.start_port <= 65535 && r.end_port >= 1 && r.end_port <= 65535
      ]
    ]))
    error_message = "Every node_type application_ports and ephemeral_ports start_port and end_port must be between 1 and 65535 -- the provider's own PortNumber validator applies to each. NOTE that the provider declares NO start-below-end rule, so an inverted range is accepted by it and by this module; the ordering is reported through the port_ranges_that_are_inverted output rather than refused, because refusing it would invent a constraint the provider does not publish."
  }
}

# -----------------------------------------------------------------------------
# Cluster behavior (secure / production defaults)
# -----------------------------------------------------------------------------

variable "reliability_level" {
  description = <<-EOT
    How many replicas of the system services the cluster maintains: `None`,
    `Bronze`, `Silver`, `Gold` or `Platinum`. REQUIRED.

        IT IS A MINIMUM NODE COUNT IN DISGUISE. Each level requires a primary node type with at least a
        given number of nodes -- `None` and `Bronze` are the small end, and `Platinum` needs nine. Setting
        a level the primary node type cannot satisfy produces a cluster that deploys and then reports
        itself unhealthy, and neither this module nor the provider counts the nodes for you.

        `None` MEANS NO REDUNDANCY FOR THE SYSTEM SERVICES, so a single node failure can take the cluster's
        own control plane with it. It exists for development clusters and is not a smaller production
        choice.

        IT CAN BE CHANGED IN PLACE, unlike most of this resource's shape, but only in steps the cluster can
        absorb -- and increasing it requires the node count to be there first.
  EOT
  type        = string
  default     = "Silver"

  validation {
    condition     = contains(["None", "Bronze", "Silver", "Gold", "Platinum"], var.reliability_level)
    error_message = "reliability_level must be one of: None, Bronze, Silver, Gold, Platinum."
  }
}

variable "upgrade_mode" {
  description = <<-EOT
    Whether Azure upgrades the cluster's Service Fabric runtime automatically:
    `Automatic` or `Manual`. REQUIRED.

        IT DECIDES WHETHER `cluster_code_version` MEANS ANYTHING. With `Automatic`, Azure chooses the
        runtime version and pinning one is refused; with `Manual`, the version is yours to set and yours to
        keep current. Choosing `Manual` and then never revisiting it is how a cluster ends up on an
        unsupported runtime, which is a state Azure eventually forces out of rather than tolerating.

        `Automatic` IS NOT UNATTENDED. Upgrades still roll through upgrade domains and are still governed
        by `upgrade_policy`'s health checks, so a cluster whose applications fail those checks stalls
        mid-upgrade rather than completing quietly.

        IT IS AN IN-PLACE UPDATE in both directions.
  EOT
  type        = string
  default     = "Automatic"

  validation {
    condition     = contains(["Automatic", "Manual"], var.upgrade_mode)
    error_message = "upgrade_mode must be one of: Automatic, Manual."
  }
}

variable "cluster_code_version" {
  description = <<-EOT
    Service Fabric runtime version to pin the cluster to.

        IT IS ONLY MEANINGFUL WHEN `upgrade_mode` IS `Manual`. With `Automatic`, Azure selects the version
        and pinning one is refused -- so this argument and that one are read together or not at all.

        IT IS `Computed` IN THE PROVIDER, which means leaving it unset does not mean "no version": Azure
        fills one in, and the effective value appears in state after the first apply rather than in the
        configuration. A plan that shows no change here on an `Automatic` cluster is not evidence the
        version is stable.

        THE PROVIDER APPLIES NO VALIDATOR, and no offline check can know which versions exist -- the set
        changes continuously as Azure publishes and retires runtimes. A version that was valid when the
        configuration was written can be refused later, during the apply.
  EOT
  type        = string
  default     = null
}

variable "add_on_features" {
  description = <<-EOT
    Optional Service Fabric add-on features to enable on the cluster.

        THE PROVIDER APPLIES NO VALIDATION TO THIS LIST AT ALL -- no closed set, no per-element check -- so
        an invented or misspelled feature name reaches Azure unaltered and is refused during the apply.
        This module adds no check either, because the set of valid features changes as Azure publishes and
        retires them, and a closed set would refuse a feature that had since been added while a failed
        `validation {}` blocks `terraform destroy`.

        ENABLING A FEATURE HERE DOES NOT CONFIGURE IT. Several add-ons need supporting resources -- storage
        accounts, diagnostics pipelines -- that this module does not create, so a feature can be enabled
        and inert.

        THE LIST IS REPLACED WHOLESALE ON CHANGE, not merged, so removing an entry disables the feature
        rather than leaving it alone.
  EOT
  type        = set(string)
  default     = []
}

variable "service_fabric_zonal_upgrade_mode" {
  description = <<-EOT
    Availability-zone upgrade behavior for the Service Fabric layer: "Hierarchical" |
    "Parallel". Leave null to use the platform default. "Hierarchical" upgrades one zone at
    a time and is the safer choice for zone-redundant clusters.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.service_fabric_zonal_upgrade_mode == null ? true : contains(["Hierarchical", "Parallel"], var.service_fabric_zonal_upgrade_mode)
    error_message = "service_fabric_zonal_upgrade_mode must be one of: Hierarchical, Parallel."
  }
}

variable "vmss_zonal_upgrade_mode" {
  description = <<-EOT
    Availability-zone upgrade behavior for the underlying VM scale sets: "Hierarchical" |
    "Parallel". Leave null to use the platform default.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.vmss_zonal_upgrade_mode == null ? true : contains(["Hierarchical", "Parallel"], var.vmss_zonal_upgrade_mode)
    error_message = "vmss_zonal_upgrade_mode must be one of: Hierarchical, Parallel."
  }
}

# -----------------------------------------------------------------------------
# Security: cluster certificate + Entra ID + client authentication
# -----------------------------------------------------------------------------

variable "azure_active_directory" {
  description = <<-EOT
    Microsoft Entra ID configuration for authenticating to the cluster's
    management endpoint and Explorer.

        ALL THREE IDENTIFIERS ARE GUIDs AND ARE EASY TO CONFUSE. `tenant_id` is the directory;
        `cluster_application_id` is the application registration representing the CLUSTER itself; and
        `client_application_id` is the one users sign in THROUGH. The provider validates all three with
        `IsUUID` -- at `terraform validate`, with no credentials -- but because all three are GUIDs,
        nothing offline can tell you that you have supplied the right one in the right place. Only the
        shape is checkable, and a swapped pair produces a cluster nobody can sign in to.

        IT DOES NOT REPLACE CERTIFICATE AUTHENTICATION. Entra ID governs the management endpoint and
        Explorer; node-to-node trust and client certificates are separate and still required.

        THE APP REGISTRATIONS ARE NOT CREATED HERE. Both must exist, with the right reply URLs and
        permissions, before the cluster is applied, and Azure reports a misconfiguration only when someone
        tries to sign in.
  EOT
  type = object({
    tenant_id              = string
    cluster_application_id = string
    client_application_id  = string
  })
  default = null

  validation {
    # ALL THREE IDs ARE `IsUUID` IN THE PROVIDER, and all three are easy to confuse with one another:
    # the tenant, the cluster's own application registration, and the client application users sign in
    # through. Passing a display name or an application (client) ID where an object ID is wanted is the
    # usual mistake, and only the GUID SHAPE is detectable offline.
    condition = var.azure_active_directory == null ? true : alltrue([
      for id in [
        var.azure_active_directory.tenant_id,
        var.azure_active_directory.cluster_application_id,
        var.azure_active_directory.client_application_id,
      ] : can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", id))
    ])
    error_message = "azure_active_directory.tenant_id, .cluster_application_id and .client_application_id must each be a GUID -- the provider validates all three with IsUUID, at terraform validate, with no credentials. Note that all three are GUIDs, so nothing offline can tell you that you have supplied the right ONE; only the shape is checkable."
  }
}

variable "certificate" {
  description = <<-EOT
    Cluster certificate identified by THUMBPRINT.

        IT CONFLICTS WITH `certificate_common_names`, and the provider declares that as a schema
        `ConflictsWith` on each of the pair -- so it fails `terraform validate` with NO credentials and is
        invisible in the binary schema. The two are alternative ways of naming the same certificate, not
        layers.

        A THUMBPRINT DOES NOT SURVIVE RENEWAL. When the certificate is reissued its thumbprint changes, so
        a cluster pinned this way needs a Terraform change at every renewal -- which is why
        `thumbprint_secondary` exists, and why `certificate_common_names` is usually the better choice for
        anything long-lived.

        THE CERTIFICATE MUST ALREADY BE ON THE NODES. This argument tells the cluster which certificate to
        trust from the local store named by `x509_store_name`; it does not install anything. Getting it
        onto the scale sets is a separate concern this module does not own.
  EOT
  type = object({
    thumbprint           = string
    thumbprint_secondary = optional(string)
    x509_store_name      = string
  })
  default = null
}

variable "certificate_common_names" {
  description = <<-EOT
    Cluster certificate identified by COMMON NAME.

        IT CONFLICTS WITH `certificate`, enforced by the provider as a schema `ConflictsWith` on each of
        the pair -- so it fails `terraform validate` with no credentials.

        A COMMON NAME SURVIVES RENEWAL WHERE A THUMBPRINT DOES NOT, which is the reason to prefer it: the
        reissued certificate keeps its subject, so the cluster keeps trusting it without a Terraform
        change. That is also its weakness -- trust is delegated to whoever can issue a certificate with
        that subject, which is why `certificate_issuer_thumbprint` exists to narrow it back down.

        THE COMMON NAME MUST MATCH `management_endpoint`. A mismatch produces a cluster that deploys and
        cannot be managed, because clients reject the certificate presented at the endpoint -- and nothing
        in Terraform or Azure reports it at apply time.
  EOT
  type = object({
    x509_store_name = string
    common_names = map(object({
      certificate_common_name       = string
      certificate_issuer_thumbprint = optional(string)
    }))
  })
  default = null

  validation {
    # BOTH DIRECTIONS OF A MUTUAL `ConflictsWith`, IN ONE CHECK ON ONE VARIABLE. Mirroring it as one
    # check per variable is a dependency CYCLE Terraform rejects outright. The pair names the cluster
    # certificate two different ways -- by thumbprint or by common name -- and they are alternatives,
    # not layers.
    condition     = var.certificate == null || var.certificate_common_names == null
    error_message = "certificate and certificate_common_names may not be set together -- they are two ways of naming the SAME cluster certificate, by thumbprint or by common name, and the provider declares them ConflictsWith each other. Choose one. Common names survive certificate renewal where a thumbprint does not, which is usually the deciding factor. This check is placed on certificate_common_names and names the other field, because two variables validating each other is a cycle."
  }
}

variable "reverse_proxy_certificate" {
  description = <<-EOT
    X.509 certificate securing the Service Fabric reverse proxy, referenced by thumbprint.
    Metadata only — no key material is accepted. Leave null to skip.
      thumbprint           = SHA-1 thumbprint of the reverse-proxy certificate
      thumbprint_secondary = optional thumbprint for rollover
      x509_store_name      = local machine store the certificate lives in (e.g. "My")
  EOT
  type = object({
    thumbprint           = string
    thumbprint_secondary = optional(string)
    x509_store_name      = string
  })
  default = null
}

variable "reverse_proxy_certificate_common_names" {
  description = <<-EOT
    Alternative to `reverse_proxy_certificate`: secure the reverse proxy by certificate
    common name(s). Metadata only.
      x509_store_name = local machine store the certificate lives in (e.g. "My")
      common_names    = map of key => {
                          certificate_common_name       = subject common name (CN)
                          certificate_issuer_thumbprint = optional issuer thumbprint pin
                        }  (at least one entry)
  EOT
  type = object({
    x509_store_name = string
    common_names = map(object({
      certificate_common_name       = string
      certificate_issuer_thumbprint = optional(string)
    }))
  })
  default = null

  validation {
    condition     = var.reverse_proxy_certificate == null || var.reverse_proxy_certificate_common_names == null
    error_message = "reverse_proxy_certificate and reverse_proxy_certificate_common_names may not be set together -- the same thumbprint-or-common-name choice as the cluster certificate, declared ConflictsWith in the provider's schema, so it fails terraform validate with no credentials."
  }
}

variable "client_certificate_thumbprint" {
  description = <<-EOT
    Client certificates permitted to authenticate to the cluster,
    by thumbprint.

        THIS IS AUTHENTICATION, NOT THE CLUSTER CERTIFICATE. `certificate` identifies the cluster to its
        clients; this identifies clients to the cluster. The two are read together constantly and mean
        opposite directions of trust.

        `is_admin` DECIDES WHETHER THE HOLDER CAN CHANGE THE CLUSTER. A client certificate without it is
        read-only; with it, the holder can deploy, upgrade and delete applications. There is nothing
        between the two, and no scoping narrower than the whole cluster.

        A THUMBPRINT IS A BEARER IDENTITY. Anyone holding the certificate is that client, it does not
        expire in any way the cluster enforces, and revoking it means editing this list and applying. There
        is no per-certificate audit trail from here.
  EOT
  type = map(object({
    thumbprint = string
    is_admin   = bool
  }))
  default = {}
}

variable "client_certificate_common_name" {
  description = <<-EOT
    Client certificates permitted to authenticate to the cluster,
    by common name.

        THE SAME AUTHENTICATION DIRECTION AS `client_certificate_thumbprint`, and the same
        survives-renewal trade-off as the cluster certificate: a common name keeps working when the
        certificate is reissued, at the cost of trusting whoever can issue one with that subject.
        `issuer_thumbprint` is what narrows that back down, and omitting it makes the grant considerably
        broader than it looks.

        `is_admin` HERE GRANTS FULL CONTROL of the cluster to anyone holding a matching certificate.
        Combined with a common-name match and no issuer pin, that is a grant worth reviewing carefully --
        it is the widest thing this resource can express.

        UNLIKE THE CLUSTER CERTIFICATE PAIR, THESE TWO DO NOT CONFLICT. Both client-certificate arguments
        can be set together, and the permitted set is their union.
  EOT
  type = map(object({
    common_name       = string
    is_admin          = bool
    issuer_thumbprint = optional(string)
  }))
  default = {}
}

# -----------------------------------------------------------------------------
# Operational: diagnostics, fabric settings, upgrade policy
# -----------------------------------------------------------------------------

variable "diagnostics_config" {
  description = <<-EOT
    Optional diagnostics storage configuration for the cluster.

        WITHOUT IT THE CLUSTER EMITS NO DIAGNOSTIC DATA ANYWHERE, and nothing reports that. A Service
        Fabric cluster is a control plane over infrastructure Terraform does not manage, so its own logs
        are frequently the only account of why an upgrade stalled or a node failed -- and a cluster
        configured without this is a cluster whose incidents cannot be reconstructed afterwards.

        IT NAMES A STORAGE ACCOUNT AND ITS KEYS. Those keys are bearer credentials with full access to the
        account and they are stored in Terraform state in plaintext; `sensitive = true` redacts plan output
        and does NOT encrypt state, so the control that matters is an encrypted, access-controlled backend.

        THE STORAGE ACCOUNT IS NOT CREATED HERE, and neither this module nor the provider checks that it
        exists, that the keys are current, or that the queue and table endpoints named actually belong to
        it.
  EOT
  type = object({
    storage_account_name       = string
    protected_account_key_name = string
    blob_endpoint              = string
    queue_endpoint             = string
    table_endpoint             = string
  })
  default = null
}

variable "fabric_settings" {
  description = <<-EOT
    Map of key => Service Fabric settings section applied to the cluster manifest. Use these
    to tune sections such as "Security" and "Reliability". Empty by default.
      name       = settings section name (e.g. "Security", "Reliability", "Federation")
      parameters = optional map of parameter name => value within that section
  EOT
  type = map(object({
    name       = string
    parameters = optional(map(string))
  }))
  default = {}
}

variable "upgrade_policy" {
  description = <<-EOT
    Health policies and timeouts governing how the cluster's runtime upgrades roll.

        SEVEN TIMEOUT FIELDS SHARE ONE FORMAT, AND IT IS STRICTER THAN IT LOOKS. The provider's rule is
        `[d.]hh:mm:ss[.ms]`: the HOUR field is two digits and capped at 23, the optional day prefix is
        separated by a PERIOD rather than a space, and the optional milliseconds are EXACTLY two digits.
        So `"1.02:00:00"` is a day and two hours, `"24:00:00"` is refused, and `"00:05:00.5"` is refused
        for having one digit of milliseconds rather than two.

        THE HEALTH POLICIES DECIDE WHETHER AN UPGRADE STALLS OR PROCEEDS. Percentages that are too strict
        stop upgrades on a cluster that is merely busy; percentages that are too loose let a failing
        upgrade continue through every upgrade domain. Neither failure is reported by Terraform -- the
        upgrade simply sits, or completes on a cluster that is no longer healthy.

        THE DELTA POLICIES ARE ABOUT CHANGE, NOT ABSOLUTE STATE. `max_delta_unhealthy_*` bounds how much
        WORSE the cluster may get during an upgrade, which is a different question from how unhealthy it
        may be overall, and the two are easy to conflate.
  EOT
  type = object({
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
  })
  default = null

  validation {
    # SEVEN TIMEOUT FIELDS SHARE ONE FORMAT, and it is stricter than "hh:mm:ss" suggests: the hour
    # field is TWO DIGITS and capped at 23, the optional day prefix is separated by a PERIOD rather
    # than a space, and the optional milliseconds are EXACTLY TWO digits. The provider states it as
    # `[d.]hh:mm:ss[.ms]`.
    condition = var.upgrade_policy == null ? true : alltrue([
      for t in [
        var.upgrade_policy.health_check_retry_timeout,
        var.upgrade_policy.health_check_stable_duration,
        var.upgrade_policy.health_check_wait_duration,
        var.upgrade_policy.upgrade_domain_timeout,
        var.upgrade_policy.upgrade_replica_set_check_timeout,
        var.upgrade_policy.upgrade_timeout,
      ] : t == null ? true : can(regex("^([0-9]+[.])?([0-1][0-9]|[2][0-3]):[0-5][0-9]:[0-5][0-9]([.][0-9][0-9])?$", t))
    ])
    error_message = "Every upgrade_policy timeout must be in the format [d.]hh:mm:ss[.ms] -- for example \"00:30:00\", \"1.02:00:00\" or \"00:05:00.50\". The rule is stricter than it looks: the HOUR field is two digits and capped at 23, the optional day prefix is separated by a PERIOD not a space, and the optional milliseconds are EXACTLY two digits. This mirrors the provider's own UpgradeTimeout validator."
  }
}

# -----------------------------------------------------------------------------
# Universal tail
# -----------------------------------------------------------------------------

variable "tags" {
  description = "Tags to apply to the Service Fabric cluster."
  type        = map(string)
  default     = {}
}

variable "timeouts" {
  description = <<-EOT
    Optional create/read/update/delete timeouts (e.g. "60m"). Service Fabric cluster
    provisioning is long-running; raise create/update if needed.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}
