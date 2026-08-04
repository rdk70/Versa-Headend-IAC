# BR-11 preflight — use_existing OCI subnets must exist before any Versa VM.

variable "resolved" { type = any }
variable "compartment_id" { type = string }

locals {
  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]
}

data "oci_core_subnet" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }

  subnet_id = each.value.existing_ref
}

locals {
  capacity_by_network = {
    for c in try(var.resolved.capacity_requirements, []) :
    try(c.network, "") => c
    if try(c.network, null) != null
  }

  existing_checks = {
    for key, subnet in data.oci_core_subnet.existing : key => {
      cidr       = subnet.cidr_block
      prefix     = tonumber(split("/", subnet.cidr_block)[1])
      min_prefix = try(local.capacity_by_network[key].min_prefix, 28)
    }
  }

  failure_messages = compact(concat(
    [
      for n in local.existing_nets :
      try(n.existing_ref, null) == null || n.existing_ref == ""
      ? "use_existing network ${n.role}@${n.site} missing existing_ref (subnet OCID)."
      : null
    ],
    [
      for key, c in local.existing_checks :
      c.prefix > c.min_prefix
      ? "BR-11: existing network ${key} (${c.cidr}) prefix /${c.prefix} is smaller than required /${c.min_prefix}."
      : null
    ]
  ))
}

resource "terraform_data" "preflight_gate" {
  input = { existing = local.existing_checks }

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
