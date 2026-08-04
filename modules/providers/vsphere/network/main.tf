variable "resolved" { type = any }
variable "datacenter" { type = string }
variable "deployment_name" { type = string }

locals {
  create_nets   = [for n in var.resolved.networks : n if n.ownership == "create"]
  existing_nets = [for n in var.resolved.networks : n if n.ownership == "use_existing"]
}

data "vsphere_datacenter" "dc" {
  name = var.datacenter
}

# Lab: create on the first host's standard vSwitch0. Production usually use_existing DPG.
data "vsphere_host" "first" {
  count         = length(local.create_nets) > 0 ? 1 : 0
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_host_port_group" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  name                = "${var.deployment_name}-${replace(each.key, "@", "-")}"
  host_system_id      = data.vsphere_host.first[0].id
  virtual_switch_name = "vSwitch0"
  vlan_id             = 0
}

data "vsphere_network" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }

  name          = each.value.existing_ref
  datacenter_id = data.vsphere_datacenter.dc.id
}

locals {
  network_ids = merge(
    { for k, p in vsphere_host_port_group.created : k => p.id },
    { for k, n in data.vsphere_network.existing : k => n.id }
  )

  network_names = merge(
    { for k, p in vsphere_host_port_group.created : k => p.name },
    { for k, n in data.vsphere_network.existing : k => n.name }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.network_ids["${n.role}@${n.site}"]
      ownership  = n.ownership
    }
  ]
}

output "network_ids" {
  value = local.network_ids
}

output "network_names" {
  value = local.network_names
}

output "provisioned_networks" {
  value = local.provisioned_networks
}
