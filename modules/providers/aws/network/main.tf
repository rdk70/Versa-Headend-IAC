variable "resolved" { type = any }
variable "vpc_cidr" { type = string }
variable "deployment_name" { type = string }
variable "zone" { type = string }
variable "tags" { type = map(string) }

locals {
  create_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "create"
  ]
  existing_nets = [
    for n in var.resolved.networks : n
    if n.ownership == "use_existing"
  ]

  need_vpc = length(local.create_nets) > 0

  # Public subnets (WAN1 or flagged public) get a public route via IGW
  public_create_keys = [
    for n in local.create_nets : "${n.role}@${n.site}"
    if n.public || n.role == "WAN1" || n.role == "MGMT"
  ]
}

resource "aws_vpc" "this" {
  count = local.need_vpc ? 1 : 0

  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(var.tags, {
    Name = "${var.deployment_name}-vpc"
  })
}

resource "aws_internet_gateway" "this" {
  count = local.need_vpc ? 1 : 0

  vpc_id = aws_vpc.this[0].id
  tags = merge(var.tags, {
    Name = "${var.deployment_name}-igw"
  })
}

data "aws_subnet" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }
  id = each.value.existing_ref
}

# Infer VPC from first existing subnet when not creating
data "aws_subnet" "existing_first" {
  count = !local.need_vpc && length(local.existing_nets) > 0 ? 1 : 0
  id    = local.existing_nets[0].existing_ref
}

locals {
  vpc_id = local.need_vpc ? aws_vpc.this[0].id : (
    length(data.aws_subnet.existing_first) > 0 ? data.aws_subnet.existing_first[0].vpc_id : null
  )
}

resource "aws_subnet" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  vpc_id                  = aws_vpc.this[0].id
  cidr_block              = each.value.cidr
  availability_zone       = var.zone
  map_public_ip_on_launch = false

  tags = merge(var.tags, {
    Name             = "${var.deployment_name}-${each.key}"
    "versa:net_role" = each.value.role
    "versa:site"     = each.value.site
  })
}

resource "aws_route_table" "public" {
  count = local.need_vpc ? 1 : 0

  vpc_id = aws_vpc.this[0].id
  tags = merge(var.tags, {
    Name = "${var.deployment_name}-rt-public"
  })
}

resource "aws_route" "default_public" {
  count = local.need_vpc ? 1 : 0

  route_table_id         = aws_route_table.public[0].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this[0].id
}

resource "aws_route_table" "private" {
  count = local.need_vpc ? 1 : 0

  vpc_id = aws_vpc.this[0].id
  tags = merge(var.tags, {
    Name = "${var.deployment_name}-rt-private"
  })
}

resource "aws_route_table_association" "created" {
  for_each = aws_subnet.created

  subnet_id = each.value.id
  route_table_id = contains(local.public_create_keys, each.key) ? (
    aws_route_table.public[0].id
  ) : aws_route_table.private[0].id
}

locals {
  subnet_ids = merge(
    { for k, s in aws_subnet.created : k => s.id },
    { for k, s in data.aws_subnet.existing : k => s.id }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.subnet_ids["${n.role}@${n.site}"]
      subnet_ids = [local.subnet_ids["${n.role}@${n.site}"]]
      route_table_id = (
        n.ownership == "create" && contains(local.public_create_keys, "${n.role}@${n.site}")
        ? try(aws_route_table.public[0].id, null)
        : n.ownership == "create"
        ? try(aws_route_table.private[0].id, null)
        : null
      )
      ownership = n.ownership
    }
  ]
}

output "vpc_id" {
  value = local.vpc_id
}

output "subnet_ids" {
  value = local.subnet_ids
}

output "provisioned_networks" {
  value = [
    for n in local.provisioned_networks : {
      for k, v in n : k => v if v != null
    }
  ]
}
