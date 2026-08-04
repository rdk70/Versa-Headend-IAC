variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "network_names" { type = map(string) }
variable "network_ids" { type = map(string) }
variable "pool_name" { type = string }
variable "deployment_name" { type = string }
variable "placement" { type = any }
variable "allow_node_replace" { type = bool }

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  root_gb = {
    for id, n in local.nodes_by_id : id => try([
      for s in n.sizing.storage : s.gb if s.name == "root"
    ][0], try(n.sizing.storage[0].gb, 80))
  }

  # dmacvicar/libvirt `source` reads a path on the OpenTofu runner (uploads over
  # SSH) or an HTTP(S) URL. A bare name (no slash) is an existing pool volume.
  image_mode = {
    for id, n in local.nodes_by_id : id => (
      can(regex("^https?://", n.image_ref.identifier)) ? "url" : (
        can(regex("[/\\\\]", n.image_ref.identifier)) ? "upload" : "pool_volume"
      )
    )
  }

  # Stable NIC order by pos (BR-04); zero-pad so map iteration stays numeric.
  ifaces_by_pos = {
    for id, n in local.nodes_by_id : id => {
      for iface in n.interfaces : format("%02d", iface.pos) => iface
    }
  }
}

# Base image: upload/URL copy into the pool, or clone an existing pool volume.
resource "libvirt_volume" "base" {
  for_each = local.nodes_by_id

  name   = "${var.deployment_name}-${each.key}-base.qcow2"
  pool   = var.pool_name
  format = "qcow2"

  source = local.image_mode[each.key] != "pool_volume" ? each.value.image_ref.identifier : null

  base_volume_name = local.image_mode[each.key] == "pool_volume" ? each.value.image_ref.identifier : null
  base_volume_pool = local.image_mode[each.key] == "pool_volume" ? var.pool_name : null
}

# Root disk: backing-file clone; size grows the volume (must be >= image virtual size).
resource "libvirt_volume" "disk" {
  for_each = local.nodes_by_id

  name           = "${var.deployment_name}-${each.key}-root.qcow2"
  pool           = var.pool_name
  base_volume_id = libvirt_volume.base[each.key].id
  size           = local.root_gb[each.key] * 1024 * 1024 * 1024
  format         = "qcow2"
}

resource "libvirt_domain" "node" {
  for_each = local.nodes_by_id

  name   = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  memory = floor(each.value.sizing.memory_gb * 1024)
  vcpu   = each.value.sizing.cpu

  cpu {
    mode = "host-passthrough"
  }

  disk {
    volume_id = libvirt_volume.disk[each.key].id
    scsi      = true
  }

  # Interface order = pos order (BR-04). VirtIO for KVM (S-02).
  dynamic "network_interface" {
    for_each = local.ifaces_by_pos[each.key]
    content {
      network_name   = var.network_names[network_interface.value.network]
      wait_for_lease = false
      # Guest static IP is Versa/Ansible; MAC left to libvirt.
    }
  }

  console {
    type        = "pty"
    target_type = "serial"
    target_port = "0"
  }

  graphics {
    type        = "vnc"
    listen_type = "address"
    autoport    = true
  }

  autostart = true

  lifecycle {
    ignore_changes = [network_interface]
  }
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id          = id
      instance_id = libvirt_domain.node[id].id
      hostname    = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [
        for i in n.interfaces : i.static_ip if i.role == "MGMT"
      ][0]
      placement = {
        for k, v in var.placement : k => v if v != null
      }
      interfaces = [
        for iface in n.interfaces : {
          name       = iface.name
          role       = iface.role
          private_ip = iface.static_ip
          public_ip  = iface.public ? iface.static_ip : null
          network_id = var.network_ids[iface.network]
        }
      ]
      security_control_ids = ["kvm-host-firewall"]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}
