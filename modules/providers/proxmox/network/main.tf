# Map ROLE@site -> Linux bridge name.
# create  → proxmox_network_linux_bridge (no ports = software bridge)
# use_existing → existing_ref as-is (must already exist on the node)

variable "resolved" { type = any }
variable "node_name" { type = string }

locals {
  create_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "create"
  ]
  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]

  # Proxmox iface names ≤10 chars; prefer explicit existing_ref, else role defaults.
  default_bridge = {
    MGMT = "vmbr0"
    CTRL = "vmbr1"
    REPL = "vmbr3"
    WAN1 = "vmbr2"
    WAN2 = "vmbr4"
    LAN1 = "vmbr5"
    LAN2 = "vmbr6"
    DMZ  = "vmbr7"
  }

  create_bridge_name = {
    for n in local.create_nets :
    "${n.role}@${n.site}" => coalesce(
      try(n.existing_ref, null),
      local.default_bridge[n.role]
    )
  }
}

# Isolated (no physical ports) Linux bridges for lab CTRL/WAN/etc.
# Do NOT set gateway — that would become the host's default route.
resource "proxmox_network_linux_bridge" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  node_name = var.node_name
  name      = local.create_bridge_name[each.key]
  comment   = "versa ${each.value.role} ${var.resolved.deployment.name}"
  autostart = true

  # Optional host address on the bridge (.1) for gateway/ARP; omit ports = VM-only L2.
  address = try(each.value.cidr, null) != null ? (
    "${cidrhost(each.value.cidr, 1)}/${split("/", each.value.cidr)[1]}"
  ) : null

  lifecycle {
    postcondition {
      condition = (
        self.address == null || each.value.cidr == null || (
          format("%s/%s", cidrhost(self.address, 0), split("/", self.address)[1]) == each.value.cidr
        )
      )
      error_message = "Created bridge ${self.name} address ${coalesce(self.address, "(none)")} does not match planned CIDR ${each.value.cidr}."
    }
  }
}

locals {
  bridges = merge(
    {
      for n in local.existing_nets :
      "${n.role}@${n.site}" => n.existing_ref
    },
    {
      for k, b in proxmox_network_linux_bridge.created :
      k => b.name
    }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.bridges["${n.role}@${n.site}"]
      ownership  = n.ownership
    }
  ]
}

output "bridges" {
  value = local.bridges
}

output "provisioned_networks" {
  value = local.provisioned_networks
}
