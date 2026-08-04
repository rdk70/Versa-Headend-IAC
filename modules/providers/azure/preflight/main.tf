# BR-11 preflight — use_existing Azure subnets must exist before any Versa VM.

variable "resolved" {
  type = any
}

locals {
  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]
}

data "azurerm_subnet" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }

  # existing_ref = full subnet resource ID
  # Parse: /subscriptions/.../resourceGroups/RG/providers/Microsoft.Network/virtualNetworks/VNET/subnets/SUBNET
  name                 = element(split("/", each.value.existing_ref), length(split("/", each.value.existing_ref)) - 1)
  virtual_network_name = element(split("/", each.value.existing_ref), length(split("/", each.value.existing_ref)) - 3)
  resource_group_name  = element(split("/", each.value.existing_ref), index(split("/", each.value.existing_ref), "resourceGroups") + 1)
}

locals {
  capacity_by_network = {
    for c in try(var.resolved.capacity_requirements, []) :
    try(c.network, "") => c
    if try(c.network, null) != null
  }

  existing_checks = {
    for key, subnet in data.azurerm_subnet.existing : key => {
      cidr       = subnet.address_prefixes[0]
      prefix     = tonumber(split("/", subnet.address_prefixes[0])[1])
      min_prefix = try(local.capacity_by_network[key].min_prefix, 28)
    }
  }

  failure_messages = compact(concat(
    [
      for n in local.existing_nets :
      try(n.existing_ref, null) == null || n.existing_ref == ""
      ? "use_existing network ${n.role}@${n.site} missing existing_ref (subnet resource ID)."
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
