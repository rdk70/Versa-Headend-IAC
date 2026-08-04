variable "resolved" { type = any }
variable "compartment_id" { type = string }
variable "vcn_cidr" { type = string }
variable "deployment_name" { type = string }
variable "freeform_tags" { type = map(string) }

locals {
  create_nets   = [for n in var.resolved.networks : n if n.ownership == "create"]
  existing_nets = [for n in var.resolved.networks : n if n.ownership == "use_existing"]
  need_vcn      = length(local.create_nets) > 0
}

resource "oci_core_vcn" "this" {
  count = local.need_vcn ? 1 : 0

  compartment_id = var.compartment_id
  display_name   = "${var.deployment_name}-vcn"
  cidr_blocks    = [var.vcn_cidr]
  freeform_tags  = var.freeform_tags
}

resource "oci_core_internet_gateway" "this" {
  count = local.need_vcn ? 1 : 0

  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this[0].id
  display_name   = "${var.deployment_name}-igw"
  enabled        = true
  freeform_tags  = var.freeform_tags
}

resource "oci_core_route_table" "public" {
  count = local.need_vcn ? 1 : 0

  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this[0].id
  display_name   = "${var.deployment_name}-rt-public"
  freeform_tags  = var.freeform_tags

  route_rules {
    network_entity_id = oci_core_internet_gateway.this[0].id
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
  }
}

data "oci_core_subnet" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }
  subnet_id = each.value.existing_ref
}

resource "oci_core_subnet" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  compartment_id             = var.compartment_id
  vcn_id                     = oci_core_vcn.this[0].id
  display_name               = replace("${var.deployment_name}-${each.key}", "@", "-")
  cidr_block                 = each.value.cidr
  route_table_id             = oci_core_route_table.public[0].id
  prohibit_public_ip_on_vnic = !(each.value.public || each.value.role == "WAN1" || each.value.role == "MGMT")
  freeform_tags              = var.freeform_tags
}

locals {
  vcn_id = local.need_vcn ? oci_core_vcn.this[0].id : (
    length(local.existing_nets) > 0 ? data.oci_core_subnet.existing[keys(data.oci_core_subnet.existing)[0]].vcn_id : null
  )

  subnet_ids = merge(
    { for k, s in oci_core_subnet.created : k => s.id },
    { for k, s in data.oci_core_subnet.existing : k => s.id }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.subnet_ids["${n.role}@${n.site}"]
      subnet_ids = [local.subnet_ids["${n.role}@${n.site}"]]
      ownership  = n.ownership
    }
  ]
}

output "vcn_id" {
  value = local.vcn_id
}

output "subnet_ids" {
  value = local.subnet_ids
}

output "provisioned_networks" {
  value = local.provisioned_networks
}
