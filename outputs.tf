output "id" {
  description = "The Azure Resource ID of the Service Fabric cluster."
  value       = azurerm_service_fabric_cluster.this.id
}

output "name" {
  description = "The name of the Service Fabric cluster."
  value       = azurerm_service_fabric_cluster.this.name
}


output "location" {
  description = "Azure region the resource is deployed in, in the canonical form Azure uses. Read from the resource rather than echoed back from var.location: the provider normalises region names, so a caller writing East US and a caller writing eastus both get eastus here. Emitted so a composition can place dependent resources in the same region without re-deriving it."
  value       = azurerm_service_fabric_cluster.this.location
}
output "cluster_endpoint" {
  description = "The cluster endpoint (internal management/gateway endpoint) computed by Azure for this cluster."
  value       = azurerm_service_fabric_cluster.this.cluster_endpoint
}

output "management_endpoint" {
  description = "The management endpoint (Service Fabric Explorer / client entry point) configured for the cluster."
  value       = azurerm_service_fabric_cluster.this.management_endpoint
}

output "reliability_level" {
  description = "The effective reliability tier of the primary node type."
  value       = azurerm_service_fabric_cluster.this.reliability_level
}

output "upgrade_mode" {
  description = "The effective runtime upgrade mode (Automatic or Manual)."
  value       = azurerm_service_fabric_cluster.this.upgrade_mode
}

output "node_type_names" {
  description = "Map of node-type key => node-type name defined on the cluster."
  value       = { for k, v in var.node_type : k => v.name }
}
output "port_ranges_that_are_inverted" {
  description = "Node types whose application_ports or ephemeral_ports declare a start_port ABOVE their end_port. NOTHING ELSE CATCHES THIS: the provider validates each port number individually with PortNumber but declares no start-below-end rule anywhere, so an inverted range passes terraform validate and terraform plan and is rejected by Azure during the apply. It is REPORTED here rather than refused because refusing it would invent a constraint the provider does not publish, and a failed validation blocks terraform destroy as well as apply. A non-empty list here is always a mistake."
  value = sort([
    for k, n in var.node_type : k
    if(n.application_ports != null && try(n.application_ports.start_port > n.application_ports.end_port, false)) ||
    (n.ephemeral_ports != null && try(n.ephemeral_ports.start_port > n.ephemeral_ports.end_port, false))
  ])
}

output "primary_node_type" {
  description = "The key of the node type marked is_primary. The primary node type runs Service Fabric's own system services, so reliability_level is effectively a minimum node count ON THIS TYPE rather than on the cluster as a whole -- a Platinum level with a small primary produces a cluster that deploys and then reports itself unhealthy, which no plan shows."
  value       = one([for k, n in var.node_type : k if n.is_primary])
}

output "cluster_certificate_is_identified_by" {
  description = "Which of the two mutually exclusive forms names the cluster certificate: \"thumbprint\", \"common_name\", or \"none\" when neither is set. The provider declares the two ConflictsWith each other, so at most one is ever present. The choice matters beyond style: a THUMBPRINT does not survive certificate renewal and needs a Terraform change at every reissue, while a COMMON NAME does survive but delegates trust to whoever can issue a certificate with that subject -- which is what certificate_issuer_thumbprint exists to narrow."
  value       = var.certificate != null ? "thumbprint" : (var.certificate_common_names != null ? "common_name" : "none")
}

output "admin_client_certificate_count" {
  description = "How many client certificates are granted is_admin, counted across both the thumbprint and common-name lists. An admin client certificate is FULL CONTROL of the cluster -- deploy, upgrade and delete applications -- with no scoping narrower than the whole cluster and nothing between admin and read-only. Emitted because the grant is a single boolean on a child object and has no other signal."
  # NO NULL GUARD, and `values()` rather than the map itself: both variables are
  # `map(object(...))` with `default = {}`, so they can never be null, and a `[]` fallback would be a
  # TUPLE where a map is expected -- which is how Terraform caught the first version of this.
  value = length([
    for c in concat(
      values(var.client_certificate_thumbprint),
      values(var.client_certificate_common_name),
    ) : c if try(c.is_admin, false)
  ])
}

output "emits_no_diagnostics" {
  description = "True when diagnostics_config is unset, meaning the cluster sends its diagnostic data nowhere. A Service Fabric cluster is a control plane over scale sets, load balancers and storage that Terraform does not manage, so its own logs are frequently the only account of why an upgrade stalled or a node failed. A cluster configured without diagnostics is one whose incidents cannot be reconstructed afterwards, and nothing -- not the apply, not the portal, not a metric -- reports the absence."
  value       = var.diagnostics_config == null
}

output "runtime_version_is_pinned" {
  description = "True when upgrade_mode is Manual, meaning the Service Fabric runtime version is yours to set and yours to keep current. cluster_code_version is only meaningful in this mode; under Automatic, Azure chooses and pinning is refused. Emitted because Manual with no review process is how a cluster reaches an unsupported runtime -- a state Azure eventually forces out of rather than tolerating, and one that no Terraform plan will ever mention."
  value       = var.upgrade_mode == "Manual"
}
