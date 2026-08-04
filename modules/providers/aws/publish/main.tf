variable "resolved" { type = any }
variable "deployment_name" { type = string }
variable "tags" { type = map(string) }

locals {
  # Nodes that need a public Elastic IP on their published MGMT (or WAN) interface
  eip_targets = {
    for pe in try(var.resolved.public_endpoints, []) :
    pe.node => pe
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

output "public_endpoints" {
  value = [
    for node, e in aws_eip.node : {
      node      = node
      public_ip = e.public_ip
      port      = 443
    }
  ]
}
