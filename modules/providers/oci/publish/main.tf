# V1: public IPs are assigned on the primary VNIC (assign_public_ip).
# Reserved public IP objects are reserved for a later pass if needed.

variable "resolved" { type = any }
variable "compartment_id" { type = string }
variable "deployment_name" { type = string }
variable "freeform_tags" { type = map(string) }

locals {
  pip_targets = {
    for pe in try(var.resolved.public_endpoints, []) :
    pe.node => pe
  }
}

output "public_ip_ids" {
  value = {}
}

output "public_ips" {
  value = {}
}

output "public_endpoints" {
  # IPs filled from compute (ephemeral/assigned on VNIC); nodes listed here for contract shape.
  value = [
    for node, pe in local.pip_targets : {
      node      = node
      public_ip = null
      port      = 443
    }
  ]
}
