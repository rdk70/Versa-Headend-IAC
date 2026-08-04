variable "resolved" { type = any }
variable "deployment_name" { type = string }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
}

output "security_control_ids" {
  value = { for t in local.component_types : t => "nutanix-network-policy" }
}
