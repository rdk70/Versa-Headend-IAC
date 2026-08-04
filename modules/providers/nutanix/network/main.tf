variable "resolved" { type = any }
variable "cluster_uuid" { type = string }
variable "subnet_vlan_base" { type = number }
variable "deployment_name" { type = string }

locals {
  create_nets   = [for n in var.resolved.networks : n if n.ownership == "create"]
  existing_nets = [for n in var.resolved.networks : n if n.ownership == "use_existing"]

  create_keys = [for n in local.create_nets : "${n.role}@${n.site}"]
  vlan_by_key = {
    for idx, key in local.create_keys : key => var.subnet_vlan_base + idx
  }
}

resource "nutanix_subnet" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  cluster_uuid       = var.cluster_uuid
  name               = "${var.deployment_name}-${replace(each.key, "@", "-")}"
  vlan_id            = local.vlan_by_key[each.key]
  subnet_type        = "VLAN"
  subnet_ip          = cidrhost(each.value.cidr, 0)
  default_gateway_ip = try(each.value.gateway, cidrhost(each.value.cidr, 1))
  prefix_length      = tonumber(split("/", each.value.cidr)[1])

  dhcp_server_address {
    ip = try(each.value.gateway, cidrhost(each.value.cidr, 1))
  }
}

data "nutanix_subnet" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }
  subnet_id = each.value.existing_ref
}

locals {
  subnet_uuids = merge(
    { for k, s in nutanix_subnet.created : k => s.id },
    { for k, s in data.nutanix_subnet.existing : k => s.id }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.subnet_uuids["${n.role}@${n.site}"]
      ownership  = n.ownership
    }
  ]
}

output "subnet_uuids" { value = local.subnet_uuids }
output "provisioned_networks" { value = local.provisioned_networks }
