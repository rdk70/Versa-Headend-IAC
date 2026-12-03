variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "instance_type_hints" { type = map(string) }
variable "project" { type = string }
variable "zone" {
  type    = string
  default = null
}
variable "region" { type = string }
variable "subnet_self_links" { type = map(string) }
variable "network_tags" { type = map(string) }
variable "external_ip_addrs" {
  type    = map(string)
  default = {}
}
variable "deployment_name" { type = string }
variable "allow_node_replace" { type = bool }

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  root_gb = {
    for id, n in local.nodes_by_id : id => try([
      for s in n.sizing.storage : s.gb if s.name == "root"
    ][0], try(n.sizing.storage[0].gb, 80))
  }

  aws_to_gcp = {
    "c5.xlarge"   = "n2-standard-4"
    "c5.2xlarge"  = "n2-standard-8"
    "c5.4xlarge"  = "n2-standard-16"
    "c5n.4xlarge" = "n2-highcpu-16"
  }

  machine_type = {
    for id, n in local.nodes_by_id : id => (
      try(can(regex("^(n2|e2|c2|c3|m1)-", var.instance_type_hints[id])), false)
      ? var.instance_type_hints[id]
      : try(
        local.aws_to_gcp[var.instance_type_hints[id]],
        n.sizing.cpu >= 16 ? "n2-standard-16" : (
          n.sizing.cpu >= 8 ? "n2-standard-8" : "n2-standard-4"
        )
      )
    )
  }

  # Zone required for GCE; default to region-a if empty.
  zone_effective = var.zone != null && var.zone != "" ? var.zone : "${var.region}-a"

  ifaces_sorted = {
    for id, n in local.nodes_by_id : id => [
      for iface in sort([
        for i in n.interfaces : format("%02d", i.pos)
      ]) : [for x in n.interfaces : x if format("%02d", x.pos) == iface][0]
    ]
  }
}

resource "google_compute_instance" "node" {
  for_each = local.nodes_by_id

  name         = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  project      = var.project
  zone         = local.zone_effective
  machine_type = local.machine_type[each.key]
  tags         = [var.network_tags[each.value.component_type]]

  boot_disk {
    initialize_params {
      image = each.value.image_ref.identifier
      size  = local.root_gb[each.key]
      type  = "pd-ssd"
    }
  }

  # Interface order = pos order (BR-04).
  dynamic "network_interface" {
    for_each = local.ifaces_sorted[each.key]
    content {
      subnetwork = var.subnet_self_links[network_interface.value.network]
      # Secondary reserved addresses are emitted on the manifest. Attaching them
      # on GCP is not implemented; a VPC will not deliver VRRP to this NIC.
      network_ip = network_interface.value.static_ip

      dynamic "access_config" {
        for_each = (
          network_interface.value.pos == 0 && contains(keys(var.external_ip_addrs), each.key)
          ? [1] : []
        )
        content {
          nat_ip = var.external_ip_addrs[each.key]
        }
      }
    }
  }

  metadata = {
    # Platform metadata only — not Versa bootstrap credentials.
    enable-oslogin = "FALSE"
  }

  labels = {
    for k, v in try(var.node_tags[each.key], {}) :
    lower(replace(k, "/[^a-zA-Z0-9_-]/", "-")) => lower(replace(v, "/[^a-zA-Z0-9_-]/", "-"))
  }

  allow_stopping_for_update = true
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id          = id
      instance_id = google_compute_instance.node[id].id
      hostname    = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [
        for i in n.interfaces : i.static_ip if i.role == "MGMT"
      ][0]
      placement = merge(
        { region = var.region },
        { zone = local.zone_effective }
      )
      interfaces = [
        for iface in n.interfaces : merge(
          {
            name       = iface.name
            role       = iface.role
            private_ip = iface.static_ip
            network_id = var.subnet_self_links[iface.network]
          },
          {
            public_ip = (
              iface.pos == 0 && contains(keys(var.external_ip_addrs), id)
              ? var.external_ip_addrs[id]
              : null
            )
          }
        )
      ]
      security_control_ids = ["tag:${var.network_tags[n.component_type]}"]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}
