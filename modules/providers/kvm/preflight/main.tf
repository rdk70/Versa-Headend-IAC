# BR-11 preflight for KVM — existing libvirt networks must exist.
# Create-mode networks skip dynamic checks. Free-address math is limited on libvirt
# vs AWS; we assert the named network exists and (when capacity requires addresses)
# that an address pool is configured.

variable "resolved" {
  type = any
}

locals {
  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]

  capacity_by_network = {
    for c in try(var.resolved.capacity_requirements, []) :
    try(c.network, "") => c
    if try(c.network, null) != null
  }
}

data "libvirt_network" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }
  name = each.value.existing_ref
}

locals {
  failure_messages = compact([
    for key, net in data.libvirt_network.existing :
    (
      try(local.capacity_by_network[key].min_free_addresses, 0) > 0 && length(try(net.addresses, [])) == 0
      ? "BR-11: existing libvirt network '${key}' (name=${net.name}) has no address pool — enlarge/reconfigure the network or create a new one."
      : null
    )
  ])
}

resource "terraform_data" "preflight_gate" {
  input = {
    existing_count = length(data.libvirt_network.existing)
  }

  lifecycle {
    precondition {
      condition     = length(local.failure_messages) == 0
      error_message = join("\n", local.failure_messages)
    }
  }
}

output "ok" {
  value = length(local.failure_messages) == 0
}
