variable "resolved" { type = any }
variable "deployment_name" { type = string }
variable "tags" { type = map(string) }

locals {
  create_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "create"
  ]
  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]
}

# Created NAT networks (isolated per role). For lab bridged/public WAN, prefer
# use_existing pointing at a host bridge (e.g. br0) prepared outside Terraform.
resource "libvirt_network" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  name      = "${var.deployment_name}-${replace(each.key, "@", "-")}"
  mode      = "nat"
  domain    = "${var.deployment_name}.local"
  addresses = [each.value.cidr]
  autostart = true

  dns {
    enabled = true
  }
}

data "libvirt_network" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }
  name = each.value.existing_ref
}

locals {
  network_names = merge(
    { for k, n in libvirt_network.created : k => n.name },
    { for k, n in data.libvirt_network.existing : k => n.name }
  )

  network_ids = merge(
    { for k, n in libvirt_network.created : k => n.id },
    { for k, n in data.libvirt_network.existing : k => n.id }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.network_ids["${n.role}@${n.site}"]
      ownership  = n.ownership
    }
  ]
}

output "network_names" {
  value = local.network_names
}

output "network_ids" {
  value = local.network_ids
}

output "provisioned_networks" {
  value = local.provisioned_networks
}
