variable "resolved" { type = any }
variable "project" { type = string }
variable "region" { type = string }
variable "vpc_cidr" { type = string }
variable "deployment_name" { type = string }
variable "labels" { type = map(string) }

locals {
  create_nets   = [for n in var.resolved.networks : n if n.ownership == "create"]
  existing_nets = [for n in var.resolved.networks : n if n.ownership == "use_existing"]
  need_vpc      = length(local.create_nets) > 0
}

resource "google_compute_network" "this" {
  count = local.need_vpc ? 1 : 0

  name                    = "${var.deployment_name}-vpc"
  project                 = var.project
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

data "google_compute_subnetwork" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }

  name    = element(split("/", each.value.existing_ref), length(split("/", each.value.existing_ref)) - 1)
  project = var.project
  region  = var.region
}

data "google_compute_subnetwork" "existing_first" {
  count = !local.need_vpc && length(local.existing_nets) > 0 ? 1 : 0

  name    = element(split("/", local.existing_nets[0].existing_ref), length(split("/", local.existing_nets[0].existing_ref)) - 1)
  project = var.project
  region  = var.region
}

resource "google_compute_subnetwork" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  name          = replace("${var.deployment_name}-${each.key}", "@", "-")
  project       = var.project
  region        = var.region
  network       = google_compute_network.this[0].id
  ip_cidr_range = each.value.cidr
}

locals {
  network_self_link = local.need_vpc ? google_compute_network.this[0].self_link : (
    length(data.google_compute_subnetwork.existing_first) > 0
    ? data.google_compute_subnetwork.existing_first[0].network
    : null
  )

  subnet_self_links = merge(
    { for k, s in google_compute_subnetwork.created : k => s.self_link },
    { for k, s in data.google_compute_subnetwork.existing : k => s.self_link }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.subnet_self_links["${n.role}@${n.site}"]
      subnet_ids = [local.subnet_self_links["${n.role}@${n.site}"]]
      ownership  = n.ownership
    }
  ]
}

output "network_self_link" {
  value = local.network_self_link
}

output "subnet_self_links" {
  value = local.subnet_self_links
}

output "provisioned_networks" {
  value = local.provisioned_networks
}
