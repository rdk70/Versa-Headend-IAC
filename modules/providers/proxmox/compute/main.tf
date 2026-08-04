variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "bridges" { type = map(string) }
variable "node_name" { type = string }
variable "datastore_id" { type = string }
variable "vm_id_base" { type = number }
variable "deployment_name" { type = string }
variable "placement" { type = any }
variable "allow_node_replace" { type = bool }

variable "guest_agent" {
  type        = bool
  default     = false
  description = "Enable QEMU guest agent on the VM (required to read actual guest IPs). Versa appliance images usually lack qemu-guest-agent — leave false unless the image runs it."
}

variable "wait_for_guest_ip" {
  type        = bool
  default     = false
  description = "Wait for guest agent to report an IPv4 after start. Only useful when guest_agent=true and the image runs qemu-guest-agent."
}

variable "disk_gb" {
  type        = map(number)
  default     = {}
  description = "Optional disk size overrides keyed by node id or component_type. Must be >= qcow2 virtual size (qemu-img info); Proxmox cannot shrink."
}

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  networks_by_key = {
    for n in var.resolved.networks : "${n.role}@${n.site}" => n
  }

  # Stable VMIDs: base + dependency_order*10 + small hash of id length
  vm_ids = {
    for id, n in local.nodes_by_id :
    id => var.vm_id_base + n.dependency_order * 10 + (length(id) % 9)
  }

  root_gb = {
    for id, n in local.nodes_by_id : id => max(
      try([for s in n.sizing.storage : s.gb if s.name == "root"][0], try(n.sizing.storage[0].gb, 80)),
      try(var.disk_gb[id], 0),
      try(var.disk_gb[n.component_type], 0)
    )
  }

  planned_mgmt_ip = {
    for id, n in local.nodes_by_id :
    id => [for i in n.interfaces : i.static_ip if i.role == "MGMT"][0]
  }

  mgmt_cidr = {
    for id, n in local.nodes_by_id :
    id => local.networks_by_key[[for i in n.interfaces : i.network if i.role == "MGMT"][0]].cidr
  }
}

resource "proxmox_virtual_environment_vm" "node" {
  for_each = local.nodes_by_id

  name      = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  node_name = var.node_name
  vm_id     = local.vm_ids[each.key]

  description = "Versa ${each.value.component_type} (${each.value.app_role})"
  tags = compact([
    try(var.node_tags[each.key]["versa:component"], null),
    try(var.node_tags[each.key]["versa:site"], null),
    var.deployment_name,
  ])

  cpu {
    cores = each.value.sizing.cpu
    type  = "host"
  }

  memory {
    dedicated = floor(each.value.sizing.memory_gb * 1024)
  }

  # Actual guest IPs (for Ansible ansible_host) come from the QEMU guest agent.
  # Do not enable unless the image runs qemu-guest-agent — otherwise apply/refresh
  # waits until agent.timeout (see bpg/proxmox docs).
  agent {
    enabled = var.guest_agent
    timeout = "5m"
    wait_for_ip {
      disabled = !(var.guest_agent && var.wait_for_guest_ip)
      ipv4     = var.guest_agent && var.wait_for_guest_ip
    }
  }

  stop_on_destroy = var.guest_agent

  operating_system {
    type = "l26"
  }

  scsi_hardware = "virtio-scsi-single"

  # Boot disk: import qcow2 then set size. size MUST be >= image virtual size
  # (qemu-img info); omitting size defaults to 8G in the provider and triggers
  # "shrinking disks is not supported". Override via disk_gb / sizing storage.
  disk {
    datastore_id = var.datastore_id
    import_from  = each.value.image_ref.identifier
    interface    = "scsi0"
    size         = local.root_gb[each.key]
    iothread     = true
    discard      = "on"
  }

  # NIC order = Pos order (BR-04)
  dynamic "network_device" {
    for_each = { for i in each.value.interfaces : i.pos => i }
    content {
      bridge   = var.bridges[network_device.value.network]
      model    = "virtio"
      firewall = false
    }
  }

  # Cloud-init drive: hint for guests that honor NoCloud (stock Ubuntu, etc.).
  # Versa appliance images typically ignore this and keep DHCP until Ansible
  # configures interfaces — same model as KVM. Prefix/gateway must match the
  # bridge's real L3 (e.g. vmbr0 = host LAN), not a fictional lab CIDR.
  initialization {
    datastore_id = var.datastore_id

    dynamic "ip_config" {
      for_each = { for i in each.value.interfaces : i.pos => i }
      content {
        ipv4 {
          address = format(
            "%s/%s",
            ip_config.value.static_ip,
            split("/", local.networks_by_key[ip_config.value.network].cidr)[1]
          )
          gateway = (
            ip_config.value.role == "MGMT"
            ? try(local.networks_by_key[ip_config.value.network].gateway, null)
            : null
          )
        }
      }
    }
  }

  on_boot = true

  # prevent_destroy is a literal (OpenTofu/TF limitation). See docs/lifecycle.md.
  lifecycle {
    prevent_destroy = true
  }
}

locals {
  # Guest-reported IPv4s (per NIC lists from agent), excluding loopback/docker.
  agent_usable_ipv4 = {
    for id, vm in proxmox_virtual_environment_vm.node : id => [
      for ip in flatten(try(vm.ipv4_addresses, [])) : ip
      if ip != "127.0.0.1" && !startswith(ip, "172.17.")
    ]
  }

  # Prefer an address inside the MGMT CIDR; else first usable; else planned static.
  # Use coalesce — try(..., null, planned) returns null successfully and skips planned.
  observed_mgmt_ip = {
    for id, n in local.nodes_by_id : id => coalesce(
      try([
        for ip in local.agent_usable_ipv4[id] : ip
        if cidrcontains(local.mgmt_cidr[id], ip)
      ][0], null),
      try(local.agent_usable_ipv4[id][0], null),
      local.planned_mgmt_ip[id]
    )
  }

  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id           = id
      instance_id  = tostring(proxmox_virtual_environment_vm.node[id].vm_id)
      hostname     = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = local.observed_mgmt_ip[id]
      placement = {
        for k, v in var.placement : k => v if v != null
      }
      interfaces = [
        for iface in n.interfaces : {
          name = iface.name
          role = iface.role
          # Observed when agent reports an address for this role's CIDR; else planned.
          private_ip = (
            iface.role == "MGMT"
            ? local.observed_mgmt_ip[id]
            : coalesce(
              try([
                for ip in local.agent_usable_ipv4[id] : ip
                if cidrcontains(local.networks_by_key[iface.network].cidr, ip)
              ][0], null),
              iface.static_ip
            )
          )
          public_ip = iface.public ? (
            iface.role == "MGMT" ? local.observed_mgmt_ip[id] : iface.static_ip
          ) : null
          network_id = var.bridges[iface.network]
        }
      ]
      security_control_ids = ["proxmox-host-firewall"]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}

output "planned_mgmt_ip" {
  value = local.planned_mgmt_ip
}
