variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "instance_type_hints" { type = map(string) }
variable "compartment_id" { type = string }
variable "availability_domain" {
  type    = string
  default = null
}
variable "subnet_ids" { type = map(string) }
variable "nsg_ids" { type = map(string) }
variable "public_ip_ids" {
  type    = map(string)
  default = {}
}
variable "public_ips" {
  type    = map(string)
  default = {}
}
variable "deployment_name" { type = string }
variable "allow_node_replace" { type = bool }

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  primary_iface = {
    for id, n in local.nodes_by_id : id => [for i in n.interfaces : i if i.pos == 0][0]
  }

  extra_ifaces = {
    for pair in flatten([
      for id, n in local.nodes_by_id : [
        for iface in n.interfaces : {
          key     = "${id}|${iface.pos}"
          node_id = id
          iface   = iface
        } if iface.pos > 0
      ]
    ]) : pair.key => pair
  }

  root_gb = {
    for id, n in local.nodes_by_id : id => try([
      for s in n.sizing.storage : s.gb if s.name == "root"
    ][0], try(n.sizing.storage[0].gb, 80))
  }

  needs_public = toset([for pe in try(var.resolved.public_endpoints, []) : pe.node])

  # Flex shapes: ocpus ≈ cpu/2 for lab (E4), memory from sizing.
  shape = {
    for id, n in local.nodes_by_id : id => (
      try(startswith(var.instance_type_hints[id], "VM."), false)
      ? var.instance_type_hints[id]
      : "VM.Standard.E4.Flex"
    )
  }

  ocpus = {
    for id, n in local.nodes_by_id : id => max(1, ceil(n.sizing.cpu / 2))
  }
}

data "oci_identity_availability_domains" "ads" {
  compartment_id = var.compartment_id
}

locals {
  # zone may be AD name or 1-based index ("1","2","3")
  ad_name = (
    var.availability_domain != null && var.availability_domain != "" && !can(regex("^[0-9]+$", var.availability_domain))
    ? var.availability_domain
    : data.oci_identity_availability_domains.ads.availability_domains[
      max(0, (try(tonumber(var.availability_domain), 1) - 1))
    ].name
  )
}

resource "oci_core_instance" "node" {
  for_each = local.nodes_by_id

  compartment_id      = var.compartment_id
  availability_domain = local.ad_name
  display_name        = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  shape               = local.shape[each.key]

  shape_config {
    ocpus         = local.ocpus[each.key]
    memory_in_gbs = each.value.sizing.memory_gb
  }

  source_details {
    source_type             = "image"
    source_id               = each.value.image_ref.identifier
    boot_volume_size_in_gbs = local.root_gb[each.key]
  }

  create_vnic_details {
    subnet_id      = var.subnet_ids[local.primary_iface[each.key].network]
    display_name   = "${each.key}-nic0"
    hostname_label = substr(replace(each.key, "/[^a-zA-Z0-9]/", ""), 0, 63)
    # Secondary reserved addresses are emitted on the manifest. Attaching them
    # on OCI is not implemented; a VCN will not deliver VRRP to this VNIC.
    private_ip       = local.primary_iface[each.key].static_ip
    assign_public_ip = contains(local.needs_public, each.key)
    nsg_ids          = [var.nsg_ids[each.value.component_type]]
  }

  freeform_tags = try(var.node_tags[each.key], {})

  metadata = {
    # Platform metadata only — Versa bootstrap password is out-of-band (Ansible).
  }
}

# Extra VNICs in pos order (BR-04).
resource "oci_core_vnic_attachment" "extra" {
  for_each = local.extra_ifaces

  instance_id  = oci_core_instance.node[each.value.node_id].id
  display_name = "${each.value.node_id}-nic${each.value.iface.pos}"

  create_vnic_details {
    subnet_id        = var.subnet_ids[each.value.iface.network]
    display_name     = "${each.value.node_id}-nic${each.value.iface.pos}"
    private_ip       = each.value.iface.static_ip
    nsg_ids          = [var.nsg_ids[local.nodes_by_id[each.value.node_id].component_type]]
    assign_public_ip = false
  }
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id          = id
      instance_id = oci_core_instance.node[id].id
      hostname    = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [
        for i in n.interfaces : i.static_ip if i.role == "MGMT"
      ][0]
      placement = {
        availability_domain = local.ad_name
      }
      interfaces = [
        for iface in n.interfaces : merge(
          {
            name       = iface.name
            role       = iface.role
            private_ip = iface.static_ip
            network_id = var.subnet_ids[iface.network]
          },
          {
            public_ip = (
              iface.pos == 0 && contains(local.needs_public, id)
              ? try(oci_core_instance.node[id].public_ip, null)
              : null
            )
          }
        )
      ]
      security_control_ids = [var.nsg_ids[n.component_type]]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}
