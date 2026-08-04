variable "resolved" { type = any }
variable "project" { type = string }
variable "region" { type = string }
variable "deployment_name" { type = string }
variable "labels" { type = map(string) }

locals {
  pip_targets = {
    for pe in try(var.resolved.public_endpoints, []) :
    pe.node => pe
  }
}

resource "google_compute_address" "node" {
  for_each = local.pip_targets

  name         = "${var.deployment_name}-${each.key}-pip"
  project      = var.project
  region       = var.region
  address_type = "EXTERNAL"
  labels = merge(var.labels, {
    "versa-node" = replace(each.key, "_", "-")
  })
}

output "external_ips" {
  value = { for k, a in google_compute_address.node : k => a.address }
}

output "public_endpoints" {
  value = [
    for node, a in google_compute_address.node : {
      node      = node
      public_ip = a.address
      port      = 443
    }
  ]
}
