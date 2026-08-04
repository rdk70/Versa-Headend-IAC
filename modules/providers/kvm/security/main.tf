# KVM has no cloud security groups. Host firewall / libvirt nwfilter is out of
# band for V1 — emit empty control IDs and rely on Ansible/host hardening later.
# security_flows from resolved are recorded in the report only.

variable "resolved" { type = any }
variable "deployment_name" { type = string }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
}

output "security_group_ids" {
  value = { for t in local.component_types : t => "kvm-host-firewall" }
}

output "note" {
  value = "KVM V1: no libvirt nwfilter rules applied; restrict SSH/HTTPS on the host or via Ansible."
}
