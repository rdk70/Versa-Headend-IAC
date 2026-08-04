variable "resolved" { type = any }
variable "namespace" { type = string }

locals {
  existing_nets = [for n in var.resolved.networks : n if n.ownership == "use_existing"]
  failure_messages = compact([
    for n in local.existing_nets :
    try(n.existing_ref, null) == null || n.existing_ref == ""
    ? "use_existing network ${n.role}@${n.site} missing existing_ref (NAD name)."
    : null
  ])
}

resource "terraform_data" "preflight_gate" {
  input = {
    namespace      = var.namespace
    existing_count = length(local.existing_nets)
  }
  lifecycle {
    precondition {
      condition     = length(local.failure_messages) == 0
      error_message = join("\n", local.failure_messages)
    }
  }
}

output "ok" { value = length(local.failure_messages) == 0 }
