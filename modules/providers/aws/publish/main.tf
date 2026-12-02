variable "resolved" { type = any }
variable "deployment_name" { type = string }
variable "tags" { type = map(string) }

locals {
  # One Elastic IP per node that publishes HTTPS on management.
  eip_targets = {
    for pe in try(var.resolved.public_endpoints, []) :
    pe.node => pe
  }

  # Controller WAN must be reachable from branches on the Internet.
  # Keyed by node id and interface pos so the address lands on that ENI.
  controller_wan = {
    for pair in flatten([
      for n in var.resolved.nodes : [
        for iface in n.interfaces : {
          key        = "${n.id}|${iface.pos}"
          node       = n.id
          pos        = iface.pos
          private_ip = iface.static_ip
        } if n.component_type == "controller" && iface.role == "WAN1"
      ]
    ]) : pair.key => pair
  }
}

resource "aws_eip" "node" {
  for_each = local.eip_targets

  domain = "vpc"
  tags = merge(var.tags, {
    Name         = "${var.deployment_name}-${each.key}-eip"
    "versa:node" = each.key
  })
}

output "eip_allocation_ids" {
  value = { for k, e in aws_eip.node : k => e.id }
}

output "eip_public_ips" {
  value = { for k, e in aws_eip.node : k => e.public_ip }
}

resource "aws_eip" "controller_wan" {
  for_each = local.controller_wan

  domain = "vpc"
  tags = merge(var.tags, {
    Name         = "${var.deployment_name}-${each.value.node}-wan-eip"
    "versa:node" = each.value.node
    "versa:role" = "WAN1"
  })
}

output "controller_wan_allocation_ids" {
  value = { for k, e in aws_eip.controller_wan : k => e.id }
}

output "controller_wan_public_ips" {
  value = { for k, e in aws_eip.controller_wan : k => e.public_ip }
}

output "public_endpoints" {
  value = [
    for node, e in aws_eip.node : {
      node      = node
      public_ip = e.public_ip
      port      = 443
    }
  ]
}
