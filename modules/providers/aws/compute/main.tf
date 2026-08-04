variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "instance_type_hints" { type = map(string) }
variable "subnet_ids" { type = map(string) }
variable "security_group_ids" { type = map(string) }
variable "eip_allocation_ids" { type = map(string) }
variable "eip_public_ips" {
  type    = map(string)
  default = {}
}
variable "deployment_name" { type = string }
variable "zone" { type = string }
variable "region" { type = string }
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
}

resource "aws_network_interface" "primary" {
  for_each = local.nodes_by_id

  subnet_id       = var.subnet_ids[local.primary_iface[each.key].network]
  private_ips     = [local.primary_iface[each.key].static_ip]
  security_groups = [var.security_group_ids[each.value.component_type]]

  tags = merge(try(var.node_tags[each.key], {}), {
    Name               = "${var.deployment_name}-${each.key}-${local.primary_iface[each.key].name}"
    "versa:node"       = each.key
    "versa:iface"      = local.primary_iface[each.key].name
    "versa:iface_role" = local.primary_iface[each.key].role
  })
}

resource "aws_network_interface" "extra" {
  for_each = local.extra_ifaces

  subnet_id       = var.subnet_ids[each.value.iface.network]
  private_ips     = [each.value.iface.static_ip]
  security_groups = [var.security_group_ids[local.nodes_by_id[each.value.node_id].component_type]]

  tags = merge(try(var.node_tags[each.value.node_id], {}), {
    Name               = "${var.deployment_name}-${each.value.node_id}-${each.value.iface.name}"
    "versa:node"       = each.value.node_id
    "versa:iface"      = each.value.iface.name
    "versa:iface_role" = each.value.iface.role
  })
}

resource "aws_instance" "node" {
  for_each = local.nodes_by_id

  ami               = each.value.image_ref.identifier
  instance_type     = lookup(var.instance_type_hints, each.key, "c5.xlarge")
  availability_zone = var.zone

  network_interface {
    device_index         = 0
    network_interface_id = aws_network_interface.primary[each.key].id
  }

  root_block_device {
    volume_size = local.root_gb[each.key]
    volume_type = "gp3"
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = merge(try(var.node_tags[each.key], {}), {
    Name = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  })

  # prevent_destroy is a literal (OpenTofu/TF limitation). See docs/lifecycle.md.
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [user_data, user_data_base64]
  }
}

resource "aws_network_interface_attachment" "extra" {
  for_each = local.extra_ifaces

  instance_id          = aws_instance.node[each.value.node_id].id
  network_interface_id = aws_network_interface.extra[each.key].id
  device_index         = each.value.iface.pos
}

resource "aws_eip_association" "mgmt" {
  for_each = var.eip_allocation_ids

  allocation_id        = each.value
  network_interface_id = aws_network_interface.primary[each.key].id
  private_ip_address   = local.primary_iface[each.key].static_ip
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id          = id
      instance_id = aws_instance.node[id].id
      hostname    = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [
        for i in n.interfaces : i.static_ip if i.role == "MGMT"
      ][0]
      placement = {
        region = var.region
        zone   = var.zone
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
              iface.pos == 0 && contains(keys(var.eip_public_ips), id)
              ? var.eip_public_ips[id]
              : null
            )
          }
        )
      ]
      security_control_ids = [var.security_group_ids[n.component_type]]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}
