variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "cluster_uuid" { type = string }
variable "subnet_uuids" { type = map(string) }
variable "deployment_name" { type = string }
variable "placement" { type = any }
variable "allow_node_replace" { type = bool }

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  root_gb = {
    for id, n in local.nodes_by_id : id => try([
      for s in n.sizing.storage : s.gb if s.name == "root"
    ][0], try(n.sizing.storage[0].gb, 80))
  }

  ifaces_sorted = {
    for id, n in local.nodes_by_id : id => [
      for key in sort([for i in n.interfaces : format("%02d", i.pos)]) :
      [for x in n.interfaces : x if format("%02d", x.pos) == key][0]
    ]
  }
}

# image_ref.identifier = Prism image UUID or name.
data "nutanix_image" "base" {
  for_each = local.nodes_by_id
  image_id = length(regexall("^[0-9a-fA-F-]{36}$", each.value.image_ref.identifier)) > 0 ? each.value.image_ref.identifier : null
  name     = length(regexall("^[0-9a-fA-F-]{36}$", each.value.image_ref.identifier)) > 0 ? null : each.value.image_ref.identifier
}

resource "nutanix_virtual_machine" "node" {
  for_each = local.nodes_by_id

  name                 = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  cluster_uuid         = var.cluster_uuid
  num_vcpus_per_socket = each.value.sizing.cpu
  num_sockets          = 1
  memory_size_mib      = each.value.sizing.memory_gb * 1024

  disk_list {
    data_source_reference = {
      kind = "image"
      uuid = data.nutanix_image.base[each.key].id
    }
    device_properties {
      disk_address = {
        device_index = 0
        adapter_type = "SCSI"
      }
      device_type = "DISK"
    }
    disk_size_mib = local.root_gb[each.key] * 1024
  }

  dynamic "nic_list" {
    for_each = local.ifaces_sorted[each.key]
    content {
      subnet_uuid = var.subnet_uuids[nic_list.value.network]
      ip_endpoint_list {
        ip   = nic_list.value.static_ip
        type = "ASSIGNED"
      }
    }
  }

  categories {
    name  = "versa-deployment"
    value = var.deployment_name
  }
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id           = id
      instance_id  = nutanix_virtual_machine.node[id].id
      hostname     = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [for i in n.interfaces : i.static_ip if i.role == "MGMT"][0]
      placement    = { for k, v in var.placement : k => v if v != null }
      interfaces = [
        for iface in n.interfaces : {
          name       = iface.name
          role       = iface.role
          private_ip = iface.static_ip
          public_ip  = iface.public ? iface.static_ip : null
          network_id = var.subnet_uuids[iface.network]
        }
      ]
      security_control_ids = ["nutanix-network-policy"]
    }
  ]
}

output "provisioned_nodes" { value = local.provisioned_nodes }
