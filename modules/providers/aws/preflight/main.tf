# BR-11 preflight — assert existing-network capacity before any Versa VM is created.
# Create-mode networks skip dynamic checks (capacity is by design).
# use_existing: verify subnet exists, has enough free addresses, and meets min_prefix.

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

data "aws_subnet" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }

  id = each.value.existing_ref
}

data "aws_network_interfaces" "in_subnet" {
  for_each = data.aws_subnet.existing

  filter {
    name   = "subnet-id"
    values = [each.value.id]
  }
}

locals {
  # Usable addresses ≈ 2^(32-prefix) - 5 (AWS reserved) - existing ENIs
  existing_checks = {
    for key, subnet in data.aws_subnet.existing : key => {
      prefix       = tonumber(split("/", subnet.cidr_block)[1])
      total_usable = pow(2, 32 - tonumber(split("/", subnet.cidr_block)[1])) - 5
      used         = length(data.aws_network_interfaces.in_subnet[key].ids)
      free         = pow(2, 32 - tonumber(split("/", subnet.cidr_block)[1])) - 5 - length(data.aws_network_interfaces.in_subnet[key].ids)
      min_free     = try(local.capacity_by_network[key].min_free_addresses, 1)
      min_prefix   = try(local.capacity_by_network[key].min_prefix, 28)
      cidr         = subnet.cidr_block
    }
  }

  failures = [
    for key, c in local.existing_checks : (
      c.prefix > c.min_prefix
      ? "BR-11: existing network ${key} (${c.cidr}) prefix /${c.prefix} is smaller than required /${c.min_prefix} — add a larger subnet or create a new network."
      : c.free < c.min_free
      ? "BR-11: existing network ${key} (${c.cidr}) has ${c.free} free addresses but needs ${c.min_free} — free addresses, enlarge the subnet, or create a new network."
      : null
    )
  ]

  failure_messages = compact(local.failures)
}

resource "terraform_data" "preflight_gate" {
  input = {
    existing = local.existing_checks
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
