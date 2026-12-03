variable "resolved" { type = any }
variable "project" { type = string }
variable "network_self_link" { type = string }
variable "deployment_name" { type = string }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
  runner_cidrs    = var.resolved.admin_access.ansible_runner_cidrs
  ssh_public      = var.resolved.admin_access.ssh_public_enabled
  admin_cidrs     = try(var.resolved.admin_access.admin_cidrs, [])

  # GCP firewall targets instances by network tag = component type.
  network_tags = { for t in local.component_types : t => t }
}

resource "google_compute_firewall" "https_public" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter", "concerto", "concerto_arbiter"], t)
  }

  name    = "${var.deployment_name}-fw-https-${each.key}"
  project = var.project
  network = var.network_self_link

  allow {
    protocol = "tcp"
    ports    = ["443"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = [each.key]
  direction     = "INGRESS"
}

resource "google_compute_firewall" "ansible_ssh" {
  count = length(local.runner_cidrs) > 0 ? 1 : 0

  name    = "${var.deployment_name}-fw-ansible-ssh"
  project = var.project
  network = var.network_self_link

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = local.runner_cidrs
  target_tags   = [for t in local.component_types : t if contains(["director", "director_arbiter"], t)]
  direction     = "INGRESS"
}

resource "google_compute_firewall" "admin_ssh" {
  count = local.ssh_public ? 1 : 0

  name    = "${var.deployment_name}-fw-admin-ssh"
  project = var.project
  network = var.network_self_link

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = local.admin_cidrs
  target_tags   = [for t in local.component_types : t if contains(["director", "director_arbiter"], t)]
  direction     = "INGRESS"
}

resource "google_compute_firewall" "headend_mesh" {
  name    = "${var.deployment_name}-fw-mesh"
  project = var.project
  network = var.network_self_link

  allow {
    protocol = "all"
  }

  source_tags = local.component_types
  target_tags = local.component_types
  direction   = "INGRESS"
}

resource "google_compute_firewall" "controller_wan" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  name    = "${var.deployment_name}-fw-wan-${each.key}"
  project = var.project
  network = var.network_self_link

  allow {
    protocol = "udp"
    ports    = ["4790", "500", "4500"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = [each.key]
  direction     = "INGRESS"
}

output "network_tags" {
  value = local.network_tags
}

output "firewall_ids" {
  value = merge(
    { for k, r in google_compute_firewall.https_public : "https-${k}" => r.id },
    { for k, r in google_compute_firewall.controller_wan : "wan-${k}" => r.id },
    { mesh = google_compute_firewall.headend_mesh.id }
  )
}
