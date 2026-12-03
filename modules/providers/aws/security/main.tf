variable "resolved" { type = any }
variable "vpc_id" { type = string }
variable "deployment_name" { type = string }
variable "tags" { type = map(string) }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
  runner_cidrs    = var.resolved.admin_access.ansible_runner_cidrs
  ssh_public      = var.resolved.admin_access.ssh_public_enabled
  admin_cidrs     = try(var.resolved.admin_access.admin_cidrs, [])
}

resource "aws_security_group" "component" {
  for_each = toset(local.component_types)

  name        = "${var.deployment_name}-sg-${each.key}"
  description = "Versa ${each.key} security group"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, {
    Name              = "${var.deployment_name}-sg-${each.key}"
    "versa:component" = each.key
  })
}

# HTTPS 443 public on Director / Concerto MGMT (when published). Analytics stays private.
resource "aws_security_group_rule" "https_public" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter", "concerto", "concerto_arbiter"], t)
  }

  type              = "ingress"
  security_group_id = aws_security_group.component[each.key].id
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "Public HTTPS (direct_ip)"
}

# Ansible runner → Director SSH (private path)
resource "aws_security_group_rule" "ansible_ssh_director" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter"], t)
  }

  type              = "ingress"
  security_group_id = aws_security_group.component[each.key].id
  from_port         = 22
  to_port           = 22
  protocol          = "tcp"
  cidr_blocks       = local.runner_cidrs
  description       = "Ansible runner SSH"
}

# Optional public SSH from admin CIDRs
resource "aws_security_group_rule" "admin_ssh" {
  for_each = local.ssh_public ? {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter"], t)
  } : {}

  type              = "ingress"
  security_group_id = aws_security_group.component[each.key].id
  from_port         = 22
  to_port           = 22
  protocol          = "tcp"
  cidr_blocks       = local.admin_cidrs
  description       = "Admin public SSH (explicit)"
}

# Headend mesh — allow all TCP within VPC between component SGs (simplified lab)
resource "aws_security_group_rule" "headend_mesh" {
  for_each = {
    for pair in setproduct(local.component_types, local.component_types) :
    "${pair[0]}<-${pair[1]}" => { dst = pair[0], src = pair[1] }
  }

  type                     = "ingress"
  security_group_id        = aws_security_group.component[each.value.dst].id
  from_port                = 0
  to_port                  = 65535
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.component[each.value.src].id
  description              = "Headend mesh TCP"
}

# Controller WAN: VXLAN / IKE
resource "aws_security_group_rule" "controller_wan_udp" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  type              = "ingress"
  security_group_id = aws_security_group.component[each.key].id
  from_port         = 4790
  to_port           = 4790
  protocol          = "udp"
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "VXLAN WAN"
}

resource "aws_security_group_rule" "controller_ike" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  type              = "ingress"
  security_group_id = aws_security_group.component[each.key].id
  from_port         = 500
  to_port           = 500
  protocol          = "udp"
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "IKE"
}

resource "aws_security_group_rule" "controller_natt" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  type              = "ingress"
  security_group_id = aws_security_group.component[each.key].id
  from_port         = 4500
  to_port           = 4500
  protocol          = "udp"
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "NAT-T"
}

resource "aws_security_group_rule" "egress_all" {
  for_each = aws_security_group.component

  type              = "egress"
  security_group_id = each.value.id
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "Allow all egress"
}

data "aws_vpc" "this" {
  id = var.vpc_id
}

# Attached only to MGMT/CTRL interfaces (see compute module); WAN stays unchanged.
resource "aws_security_group" "icmp_internal" {
  name        = "${var.deployment_name}-sg-icmp-internal"
  description = "ICMP from instances in the VPC (MGMT and CTRL interfaces)"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, {
    Name = "${var.deployment_name}-sg-icmp-internal"
  })
}

resource "aws_security_group_rule" "icmp_internal" {
  type              = "ingress"
  security_group_id = aws_security_group.icmp_internal.id
  from_port         = -1
  to_port           = -1
  protocol          = "icmp"
  cidr_blocks       = [for a in data.aws_vpc.this.cidr_block_associations : a.cidr_block]
  description       = "ICMP from VPC"
}

output "icmp_internal_security_group_id" {
  value = aws_security_group.icmp_internal.id
}

output "security_group_ids" {
  value = { for k, sg in aws_security_group.component : k => sg.id }
}
