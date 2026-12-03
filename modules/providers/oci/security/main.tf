variable "resolved" { type = any }
variable "compartment_id" { type = string }
variable "vcn_id" { type = string }
variable "vcn_cidr" { type = string }
variable "deployment_name" { type = string }
variable "freeform_tags" { type = map(string) }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
  runner_cidrs    = var.resolved.admin_access.ansible_runner_cidrs
  ssh_public      = var.resolved.admin_access.ssh_public_enabled
  admin_cidrs     = try(var.resolved.admin_access.admin_cidrs, [])
}

resource "oci_core_network_security_group" "component" {
  for_each = toset(local.component_types)

  compartment_id = var.compartment_id
  vcn_id         = var.vcn_id
  display_name   = "${var.deployment_name}-nsg-${each.key}"
  freeform_tags  = merge(var.freeform_tags, { "versa:component" = each.key })
}

resource "oci_core_network_security_group_security_rule" "https_public" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter", "concerto", "concerto_arbiter"], t)
  }

  network_security_group_id = oci_core_network_security_group.component[each.key].id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"
  description               = "HTTPS public"

  tcp_options {
    destination_port_range {
      min = 443
      max = 443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "ansible_ssh" {
  for_each = length(local.runner_cidrs) > 0 ? {
    for pair in setproduct(
      [for t in local.component_types : t if contains(["director", "director_arbiter"], t)],
      local.runner_cidrs
    ) : "${pair[0]}|${pair[1]}" => { type = pair[0], cidr = pair[1] }
  } : {}

  network_security_group_id = oci_core_network_security_group.component[each.value.type].id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = each.value.cidr
  source_type               = "CIDR_BLOCK"
  description               = "Ansible SSH"

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_network_security_group_security_rule" "admin_ssh" {
  for_each = local.ssh_public ? {
    for pair in setproduct(
      [for t in local.component_types : t if contains(["director", "director_arbiter"], t)],
      local.admin_cidrs
    ) : "${pair[0]}|${pair[1]}" => { type = pair[0], cidr = pair[1] }
  } : {}

  network_security_group_id = oci_core_network_security_group.component[each.value.type].id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = each.value.cidr
  source_type               = "CIDR_BLOCK"
  description               = "Admin SSH"

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_network_security_group_security_rule" "headend_mesh" {
  for_each = toset(local.component_types)

  network_security_group_id = oci_core_network_security_group.component[each.key].id
  direction                 = "INGRESS"
  protocol                  = "all"
  source_type               = "CIDR_BLOCK"
  source                    = var.vcn_cidr
  description               = "Headend VCN mesh"
}

resource "oci_core_network_security_group_security_rule" "controller_wan_udp" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  network_security_group_id = oci_core_network_security_group.component[each.key].id
  direction                 = "INGRESS"
  protocol                  = "17"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"
  description               = "SD-WAN UDP"

  udp_options {
    destination_port_range {
      min = 4790
      max = 4790
    }
  }
}

resource "oci_core_network_security_group_security_rule" "controller_ike" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  network_security_group_id = oci_core_network_security_group.component[each.key].id
  direction                 = "INGRESS"
  protocol                  = "17"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"
  description               = "IKE"

  udp_options {
    destination_port_range {
      min = 500
      max = 500
    }
  }
}

resource "oci_core_network_security_group_security_rule" "controller_natt" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  network_security_group_id = oci_core_network_security_group.component[each.key].id
  direction                 = "INGRESS"
  protocol                  = "17"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"
  description               = "NAT-T"

  udp_options {
    destination_port_range {
      min = 4500
      max = 4500
    }
  }
}

output "nsg_ids" {
  value = { for k, n in oci_core_network_security_group.component : k => n.id }
}
