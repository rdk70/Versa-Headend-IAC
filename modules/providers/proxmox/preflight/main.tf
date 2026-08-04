# BR-11 / presence + CIDR preflight — Proxmox node must exist; use_existing
# bridges need existing_ref; planned CIDR must match the bridge's real L3.

variable "resolved" { type = any }
variable "node_name" { type = string }

variable "proxmox_endpoint" {
  type        = string
  description = "Proxmox API URL (same as provider endpoint)"
}

variable "proxmox_username" {
  type    = string
  default = "root@pam"
}

variable "proxmox_insecure" {
  type    = bool
  default = true
}

data "proxmox_virtual_environment_nodes" "all" {}

locals {
  node_names = [for n in data.proxmox_virtual_environment_nodes.all.names : n]
  node_ok    = contains(local.node_names, var.node_name)

  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]

  # Only verify when operator supplied a planning CIDR.
  existing_with_cidr = {
    for n in local.existing_nets :
    "${n.role}@${n.site}" => n
    if try(n.cidr, null) != null && try(n.existing_ref, null) != null && n.existing_ref != ""
  }

  python = (substr(abspath(path.root), 1, 1) == ":" ? "python" : "python3")
}

# Read live bridge address via Proxmox API (password from env, not state).
data "external" "bridge_cidr" {
  for_each = local.existing_with_cidr

  program = [local.python, "${path.module}/read_bridge_cidr.py"]

  query = {
    endpoint = var.proxmox_endpoint
    node     = var.node_name
    iface    = each.value.existing_ref
    username = var.proxmox_username
    insecure = var.proxmox_insecure ? "true" : "false"
  }
}

locals {
  cidr_mismatch_messages = [
    for key, n in local.existing_with_cidr : (
      data.external.bridge_cidr[key].result.missing_address == "true"
      ? "BR-11/preflight: bridge '${n.existing_ref}' for ${key} has no IPv4 address on the host; cannot verify planned CIDR ${n.cidr}. Assign an address on the bridge or fix tfvars."
      : data.external.bridge_cidr[key].result.network != n.cidr
      ? "BR-11/preflight: network ${key} planned CIDR ${n.cidr} does not match bridge ${n.existing_ref} actual network ${data.external.bridge_cidr[key].result.network} (host ${data.external.bridge_cidr[key].result.address}). Update networks.${key}.cidr in tfvars to match the bridge."
      : null
    )
  ]

  failure_messages = compact(concat(
    [local.node_ok ? null : "BR-11/preflight: Proxmox node '${var.node_name}' not found. Available: ${join(", ", local.node_names)}."],
    [for n in local.existing_nets : try(n.existing_ref, null) == null || try(n.existing_ref, "") == "" ? "use_existing network ${n.role}@${n.site} missing existing_ref (bridge name)." : null],
    local.cidr_mismatch_messages
  ))
}

resource "terraform_data" "preflight_gate" {
  input = {
    node          = var.node_name
    bridge_cidrs  = { for k, d in data.external.bridge_cidr : k => d.result }
    planned_cidrs = { for k, n in local.existing_with_cidr : k => n.cidr }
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

output "bridge_cidrs" {
  value = { for k, d in data.external.bridge_cidr : k => d.result }
}
