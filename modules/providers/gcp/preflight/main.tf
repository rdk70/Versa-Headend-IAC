# BR-11 preflight — use_existing GCP subnets must exist before any Versa VM.

variable "resolved" { type = any }
variable "project" { type = string }
variable "region" { type = string }

locals {
  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]
}

data "google_compute_subnetwork" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }

  # existing_ref = subnet self-link or name
  name    = element(split("/", each.value.existing_ref), length(split("/", each.value.existing_ref)) - 1)
  project = var.project
  region  = var.region
}

locals {
  capacity_by_network = {
    for c in try(var.resolved.capacity_requirements, []) :
    try(c.network, "") => c
    if try(c.network, null) != null
  }

  existing_checks = {
    for key, subnet in data.google_compute_subnetwork.existing : key => {
      cidr       = subnet.ip_cidr_range
      prefix     = tonumber(split("/", subnet.ip_cidr_range)[1])
      min_prefix = try(local.capacity_by_network[key].min_prefix, 28)
    }
  }

  failure_messages = compact(concat(
    [
      for n in local.existing_nets :
      try(n.existing_ref, null) == null || n.existing_ref == ""
      ? "use_existing network ${n.role}@${n.site} missing existing_ref (subnet self-link or name)."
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
