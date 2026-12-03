variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "instance_type_hints" { type = map(string) }
variable "subnet_ids" { type = map(string) }
variable "security_group_ids" { type = map(string) }
variable "icmp_internal_security_group_id" { type = string }
variable "eip_allocation_ids" { type = map(string) }
variable "eip_public_ips" {
  type    = map(string)
  default = {}
}
variable "controller_wan_allocation_ids" {
  type    = map(string)
  default = {}
}
variable "controller_wan_public_ips" {
  type    = map(string)
  default = {}
}
variable "deployment_name" { type = string }
variable "zone" { type = string }
variable "region" { type = string }
variable "allow_node_replace" { type = bool }

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  icmp_internal_roles = ["MGMT", "CTRL"]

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

  sizing_root_gb = {
    for id, n in local.nodes_by_id : id => try([
      for s in n.sizing.storage : s.gb if s.name == "root"
    ][0], try(n.sizing.storage[0].gb, 80))
  }

  # EC2 rejects a root volume smaller than the AMI's root snapshot.
  ami_root_gb = {
    for ami_id, ami in data.aws_ami.node : ami_id => try(tonumber([
      for b in ami.block_device_mappings : b.ebs.volume_size if b.device_name == ami.root_device_name
    ][0]), 0)
  }

  root_gb = {
    for id, n in local.nodes_by_id : id => max(
      local.sizing_root_gb[id],
      local.ami_root_gb[n.image_ref.identifier]
    )
  }
}

data "aws_ami" "node" {
  for_each = toset([for n in local.nodes_by_id : n.image_ref.identifier])

  filter {
    name   = "image-id"
    values = [each.key]
  }
}

resource "aws_network_interface" "primary" {
  for_each = local.nodes_by_id

  subnet_id               = var.subnet_ids[local.primary_iface[each.key].network]
  private_ip_list_enabled = true
  # The first address is the primary. A change to it replaces the interface.
  private_ip_list = concat(
    [local.primary_iface[each.key].static_ip],
    [for s in try(local.primary_iface[each.key].secondary_ips, []) : s.ip]
  )
  security_groups = concat(
    [var.security_group_ids[each.value.component_type]],
    contains(local.icmp_internal_roles, local.primary_iface[each.key].role) ? [var.icmp_internal_security_group_id] : []
  )

  tags = merge(try(var.node_tags[each.key], {}), {
    Name               = "${var.deployment_name}-${each.key}-${local.primary_iface[each.key].name}"
    "versa:node"       = each.key
    "versa:iface"      = local.primary_iface[each.key].name
    "versa:iface_role" = local.primary_iface[each.key].role
  })

  lifecycle {
    postcondition {
      condition     = self.private_ip == local.primary_iface[each.key].static_ip
      error_message = "ENI ${each.key} ${local.primary_iface[each.key].name}: primary address is ${self.private_ip}, expected ${local.primary_iface[each.key].static_ip}."
    }
  }
}

resource "aws_network_interface" "extra" {
  for_each = local.extra_ifaces

  subnet_id               = var.subnet_ids[each.value.iface.network]
  private_ip_list_enabled = true
  # The first address is the primary. A change to it replaces the interface.
  private_ip_list = concat(
    [each.value.iface.static_ip],
    [for s in try(each.value.iface.secondary_ips, []) : s.ip]
  )
  security_groups = concat(
    [var.security_group_ids[local.nodes_by_id[each.value.node_id].component_type]],
    contains(local.icmp_internal_roles, each.value.iface.role) ? [var.icmp_internal_security_group_id] : []
  )

  tags = merge(try(var.node_tags[each.value.node_id], {}), {
    Name               = "${var.deployment_name}-${each.value.node_id}-${each.value.iface.name}"
    "versa:node"       = each.value.node_id
    "versa:iface"      = each.value.iface.name
    "versa:iface_role" = each.value.iface.role
  })

  lifecycle {
    postcondition {
      condition     = self.private_ip == each.value.iface.static_ip
      error_message = "ENI ${each.value.node_id} ${each.value.iface.name}: primary address is ${self.private_ip}, expected ${each.value.iface.static_ip}."
    }
  }
}

# Every ENI is attached at launch so the guest sees all interfaces during its
# first network configuration; ENIs hot-attached after boot stay unconfigured.
resource "aws_launch_template" "node" {
  for_each = local.nodes_by_id

  name = "${var.deployment_name}-${each.key}"

  dynamic "network_interfaces" {
    for_each = { for iface in each.value.interfaces : tostring(iface.pos) => iface }
    content {
      device_index = network_interfaces.value.pos
      network_interface_id = (
        network_interfaces.value.pos == 0
        ? aws_network_interface.primary[each.key].id
        : aws_network_interface.extra["${each.key}|${network_interfaces.value.pos}"].id
      )
    }
  }

  tags = merge(try(var.node_tags[each.key], {}), {
    Name = "${var.deployment_name}-${each.key}"
  })
}

resource "aws_instance" "node" {
  for_each = local.nodes_by_id

  ami           = each.value.image_ref.identifier
  instance_type = lookup(var.instance_type_hints, each.key, "c5.xlarge")

  launch_template {
    id      = aws_launch_template.node[each.key].id
    version = aws_launch_template.node[each.key].latest_version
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
  # launch_template is launch-time only; ignoring it keeps instances created
  # before launch templates (attachment-based ENIs) from being replaced.
  lifecycle {
    prevent_destroy = false
    # tags: account automation adds CreatedBy/Owner/duration/sourceIP after
    # create. Ignoring them keeps a later plan from stripping those keys.
    ignore_changes = [user_data, user_data_base64, launch_template, root_block_device[0].tags, tags, tags_all]
  }
}

# Deployments created before launch templates tracked hot-attached ENIs here.
# A removed block forgets them without detaching, so the ENIs stay attached.
# OpenTofu 1.8 (the CI pin) rejects a lifecycle block inside removed; the
# default is already to forget rather than destroy.
removed {
  from = aws_network_interface_attachment.extra
}

resource "aws_eip_association" "mgmt" {
  for_each = var.eip_allocation_ids

  allocation_id        = each.value
  network_interface_id = aws_network_interface.primary[each.key].id
  private_ip_address   = local.primary_iface[each.key].static_ip
}

resource "aws_eip_association" "controller_wan" {
  for_each = var.controller_wan_allocation_ids

  allocation_id        = each.value
  network_interface_id = aws_network_interface.extra[each.key].id
  private_ip_address   = local.extra_ifaces[each.key].iface.static_ip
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
        for iface in n.interfaces : {
          pos  = iface.pos
          name = iface.name
          role = iface.role
          private_ip = (
            iface.pos == 0
            ? aws_network_interface.primary[id].private_ip
            : aws_network_interface.extra["${id}|${iface.pos}"].private_ip
          )
          network_id = var.subnet_ids[iface.network]
          mac_address = (
            iface.pos == 0
            ? aws_network_interface.primary[id].mac_address
            : aws_network_interface.extra["${id}|${iface.pos}"].mac_address
          )
          public_ip = (
            iface.pos == 0 && contains(keys(var.eip_public_ips), id) ? var.eip_public_ips[id] :
            contains(keys(var.controller_wan_public_ips), "${id}|${iface.pos}") ? var.controller_wan_public_ips["${id}|${iface.pos}"] :
            null
          )
          secondary_ips = try(iface.secondary_ips, [])
        }
      ]
      security_control_ids = [var.security_group_ids[n.component_type]]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}
