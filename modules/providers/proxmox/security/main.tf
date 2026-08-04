# No Proxmox equivalent of AWS SGs in V1 — host/firewall / Ansible later.

variable "resolved" { type = any }
variable "deployment_name" { type = string }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
}

output "security_group_ids" {
  value = { for t in local.component_types : t => "proxmox-host-firewall" }
}
