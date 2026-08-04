variable "resolved" { type = any }
variable "deployment_name" { type = string }
variable "namespace" { type = string }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
}

# NetworkPolicy stub — deny-by-default left to cluster admins / Ansible in V1.
output "security_control_ids" {
  value = { for t in local.component_types : t => "openshift-networkpolicy:${var.namespace}" }
}
