variable "resolved" { type = any }

locals {
  mgmt_ip = {
    for n in var.resolved.nodes : n.id => [
      for i in n.interfaces : i.static_ip if i.role == "MGMT"
    ][0]
  }

  public_endpoints = [
    for pe in try(var.resolved.public_endpoints, []) : {
      node      = pe.node
      public_ip = local.mgmt_ip[pe.node]
      port      = 443
    }
  ]
}

output "public_endpoints" {
  value = local.public_endpoints
}
