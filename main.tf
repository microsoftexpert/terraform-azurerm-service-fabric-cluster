# Classic (non-managed) Azure Service Fabric cluster.
# Single keystone resource named `this`; every optional/repeating block is rendered
# through a dynamic block with try() on each optional field, so an omitted input renders
# as absent rather than as an error.

resource "azurerm_service_fabric_cluster" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location

  reliability_level   = var.reliability_level
  upgrade_mode        = var.upgrade_mode
  vm_image            = var.vm_image
  management_endpoint = var.management_endpoint

  cluster_code_version              = var.cluster_code_version
  add_on_features                   = var.add_on_features
  service_fabric_zonal_upgrade_mode = var.service_fabric_zonal_upgrade_mode
  vmss_zonal_upgrade_mode           = var.vmss_zonal_upgrade_mode

  dynamic "node_type" {
    for_each = var.node_type
    content {
      name                        = node_type.value.name
      instance_count              = node_type.value.instance_count
      is_primary                  = node_type.value.is_primary
      client_endpoint_port        = node_type.value.client_endpoint_port
      http_endpoint_port          = node_type.value.http_endpoint_port
      durability_level            = try(node_type.value.durability_level, null)
      is_stateless                = try(node_type.value.is_stateless, null)
      multiple_availability_zones = try(node_type.value.multiple_availability_zones, null)
      reverse_proxy_endpoint_port = try(node_type.value.reverse_proxy_endpoint_port, null)
      capacities                  = try(node_type.value.capacities, null)
      placement_properties        = try(node_type.value.placement_properties, null)

      dynamic "application_ports" {
        for_each = try(node_type.value.application_ports, null) != null ? [node_type.value.application_ports] : []
        content {
          start_port = application_ports.value.start_port
          end_port   = application_ports.value.end_port
        }
      }

      dynamic "ephemeral_ports" {
        for_each = try(node_type.value.ephemeral_ports, null) != null ? [node_type.value.ephemeral_ports] : []
        content {
          start_port = ephemeral_ports.value.start_port
          end_port   = ephemeral_ports.value.end_port
        }
      }
    }
  }

  dynamic "azure_active_directory" {
    for_each = var.azure_active_directory != null ? [var.azure_active_directory] : []
    content {
      tenant_id              = azure_active_directory.value.tenant_id
      cluster_application_id = azure_active_directory.value.cluster_application_id
      client_application_id  = azure_active_directory.value.client_application_id
    }
  }

  dynamic "certificate" {
    for_each = var.certificate != null ? [var.certificate] : []
    content {
      thumbprint           = certificate.value.thumbprint
      thumbprint_secondary = try(certificate.value.thumbprint_secondary, null)
      x509_store_name      = certificate.value.x509_store_name
    }
  }

  dynamic "certificate_common_names" {
    for_each = var.certificate_common_names != null ? [var.certificate_common_names] : []
    content {
      x509_store_name = certificate_common_names.value.x509_store_name

      dynamic "common_names" {
        for_each = certificate_common_names.value.common_names
        content {
          certificate_common_name       = common_names.value.certificate_common_name
          certificate_issuer_thumbprint = try(common_names.value.certificate_issuer_thumbprint, null)
        }
      }
    }
  }

  dynamic "reverse_proxy_certificate" {
    for_each = var.reverse_proxy_certificate != null ? [var.reverse_proxy_certificate] : []
    content {
      thumbprint           = reverse_proxy_certificate.value.thumbprint
      thumbprint_secondary = try(reverse_proxy_certificate.value.thumbprint_secondary, null)
      x509_store_name      = reverse_proxy_certificate.value.x509_store_name
    }
  }

  dynamic "reverse_proxy_certificate_common_names" {
    for_each = var.reverse_proxy_certificate_common_names != null ? [var.reverse_proxy_certificate_common_names] : []
    content {
      x509_store_name = reverse_proxy_certificate_common_names.value.x509_store_name

      dynamic "common_names" {
        for_each = reverse_proxy_certificate_common_names.value.common_names
        content {
          certificate_common_name       = common_names.value.certificate_common_name
          certificate_issuer_thumbprint = try(common_names.value.certificate_issuer_thumbprint, null)
        }
      }
    }
  }

  dynamic "client_certificate_thumbprint" {
    for_each = var.client_certificate_thumbprint
    content {
      thumbprint = client_certificate_thumbprint.value.thumbprint
      is_admin   = client_certificate_thumbprint.value.is_admin
    }
  }

  dynamic "client_certificate_common_name" {
    for_each = var.client_certificate_common_name
    content {
      common_name       = client_certificate_common_name.value.common_name
      is_admin          = client_certificate_common_name.value.is_admin
      issuer_thumbprint = try(client_certificate_common_name.value.issuer_thumbprint, null)
    }
  }

  dynamic "diagnostics_config" {
    for_each = var.diagnostics_config != null ? [var.diagnostics_config] : []
    content {
      storage_account_name       = diagnostics_config.value.storage_account_name
      protected_account_key_name = diagnostics_config.value.protected_account_key_name
      blob_endpoint              = diagnostics_config.value.blob_endpoint
      queue_endpoint             = diagnostics_config.value.queue_endpoint
      table_endpoint             = diagnostics_config.value.table_endpoint
    }
  }

  dynamic "fabric_settings" {
    for_each = var.fabric_settings
    content {
      name       = fabric_settings.value.name
      parameters = try(fabric_settings.value.parameters, null)
    }
  }

  dynamic "upgrade_policy" {
    for_each = var.upgrade_policy != null ? [var.upgrade_policy] : []
    content {
      force_restart_enabled             = try(upgrade_policy.value.force_restart_enabled, null)
      health_check_retry_timeout        = try(upgrade_policy.value.health_check_retry_timeout, null)
      health_check_stable_duration      = try(upgrade_policy.value.health_check_stable_duration, null)
      health_check_wait_duration        = try(upgrade_policy.value.health_check_wait_duration, null)
      upgrade_domain_timeout            = try(upgrade_policy.value.upgrade_domain_timeout, null)
      upgrade_replica_set_check_timeout = try(upgrade_policy.value.upgrade_replica_set_check_timeout, null)
      upgrade_timeout                   = try(upgrade_policy.value.upgrade_timeout, null)

      dynamic "delta_health_policy" {
        for_each = try(upgrade_policy.value.delta_health_policy, null) != null ? [upgrade_policy.value.delta_health_policy] : []
        content {
          max_delta_unhealthy_applications_percent         = try(delta_health_policy.value.max_delta_unhealthy_applications_percent, null)
          max_delta_unhealthy_nodes_percent                = try(delta_health_policy.value.max_delta_unhealthy_nodes_percent, null)
          max_upgrade_domain_delta_unhealthy_nodes_percent = try(delta_health_policy.value.max_upgrade_domain_delta_unhealthy_nodes_percent, null)
        }
      }

      dynamic "health_policy" {
        for_each = try(upgrade_policy.value.health_policy, null) != null ? [upgrade_policy.value.health_policy] : []
        content {
          max_unhealthy_applications_percent = try(health_policy.value.max_unhealthy_applications_percent, null)
          max_unhealthy_nodes_percent        = try(health_policy.value.max_unhealthy_nodes_percent, null)
        }
      }
    }
  }

  tags = var.tags

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []
    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}
