variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "datacenter" { type = string }
variable "cluster" { type = string }
variable "datastore" { type = string }
variable "folder" { type = string }
variable "resource_pool" { type = string }
variable "network_ids" { type = map(string) }
variable "network_names" { type = map(string) }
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

data "vsphere_datacenter" "dc" {
  name = var.datacenter
}

data "vsphere_compute_cluster" "cluster" {
  name          = var.cluster
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_datastore" "ds" {
  name          = var.datastore
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_resource_pool" "pool" {
  name          = var.resource_pool != "" ? var.resource_pool : "${var.cluster}/Resources"
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Template name = image_ref.identifier (content library / VM template name).
data "vsphere_virtual_machine" "template" {
  for_each = local.nodes_by_id

  name          = each.value.image_ref.identifier
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_virtual_machine" "node" {
  for_each = local.nodes_by_id

  name             = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  resource_pool_id = data.vsphere_resource_pool.pool.id
  datastore_id     = data.vsphere_datastore.ds.id
  folder           = var.folder != "" ? var.folder : null
  num_cpus         = each.value.sizing.cpu
  memory           = each.value.sizing.memory_gb * 1024
  guest_id         = data.vsphere_virtual_machine.template[each.key].guest_id
  scsi_type        = data.vsphere_virtual_machine.template[each.key].scsi_type
  firmware         = try(data.vsphere_virtual_machine.template[each.key].firmware, "bios")

  # Wait for net is off — Versa images often lack guest tools for IP wait.
  wait_for_guest_net_timeout = 0
  wait_for_guest_ip_timeout  = 0

  disk {
    label            = "disk0"
    size             = max(local.root_gb[each.key], data.vsphere_virtual_machine.template[each.key].disks.0.size)
    eagerly_scrub    = false
    thin_provisioned = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.template[each.key].id
  }

  # Interface order = pos; VMXNET3 per S-02.
  dynamic "network_interface" {
    for_each = local.ifaces_sorted[each.key]
    content {
      network_id   = var.network_ids[network_interface.value.network]
      adapter_type = "vmxnet3"
    }
  }

  extra_config = {
    for k, v in try(var.node_tags[each.key], {}) : "guestinfo.versa.${k}" => v
  }

  lifecycle {
    ignore_changes = [annotation]
  }
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id          = id
      instance_id = vsphere_virtual_machine.node[id].id
      hostname    = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [
        for i in n.interfaces : i.static_ip if i.role == "MGMT"
      ][0]
      placement = { for k, v in var.placement : k => v if v != null }
      interfaces = [
        for iface in n.interfaces : {
          name       = iface.name
          role       = iface.role
          private_ip = iface.static_ip
          public_ip  = iface.public ? iface.static_ip : null
          network_id = var.network_ids[iface.network]
        }
      ]
      security_control_ids = ["vsphere-host-firewall"]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}
