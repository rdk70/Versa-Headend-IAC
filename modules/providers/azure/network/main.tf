variable "resolved" { type = any }
variable "vnet_cidr" { type = string }
variable "deployment_name" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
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

  need_vnet = length(local.create_nets) > 0

  public_create_keys = [
    for n in local.create_nets : "${n.role}@${n.site}"
    if n.public || n.role == "WAN1" || n.role == "MGMT"
  ]
}

resource "azurerm_virtual_network" "this" {
  count = local.need_vnet ? 1 : 0

  name                = "${var.deployment_name}-vnet"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.vnet_cidr]
  tags                = var.tags
}

data "azurerm_subnet" "existing" {
  for_each = {
    for n in local.existing_nets : "${n.role}@${n.site}" => n
  }

  name                 = element(split("/", each.value.existing_ref), length(split("/", each.value.existing_ref)) - 1)
  virtual_network_name = element(split("/", each.value.existing_ref), length(split("/", each.value.existing_ref)) - 3)
  resource_group_name  = element(split("/", each.value.existing_ref), index(split("/", each.value.existing_ref), "resourceGroups") + 1)
}

data "azurerm_subnet" "existing_first" {
  count = !local.need_vnet && length(local.existing_nets) > 0 ? 1 : 0

  name                 = element(split("/", local.existing_nets[0].existing_ref), length(split("/", local.existing_nets[0].existing_ref)) - 1)
  virtual_network_name = element(split("/", local.existing_nets[0].existing_ref), length(split("/", local.existing_nets[0].existing_ref)) - 3)
  resource_group_name  = element(split("/", local.existing_nets[0].existing_ref), index(split("/", local.existing_nets[0].existing_ref), "resourceGroups") + 1)
}

locals {
  # azurerm_subnet data has no virtual_network_id; derive from subnet resource id.
  vnet_id = local.need_vnet ? azurerm_virtual_network.this[0].id : (
    length(data.azurerm_subnet.existing_first) > 0
    ? regex("^(.*)/subnets/[^/]+$", data.azurerm_subnet.existing_first[0].id)[0]
    : null
  )
  vnet_name = local.need_vnet ? azurerm_virtual_network.this[0].name : (
    length(local.existing_nets) > 0
    ? element(split("/", local.existing_nets[0].existing_ref), length(split("/", local.existing_nets[0].existing_ref)) - 3)
    : null
  )
}

resource "azurerm_subnet" "created" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  name                 = replace("${var.deployment_name}-${each.key}", "@", "-")
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this[0].name
  address_prefixes     = [each.value.cidr]
}

# Default outbound via Internet for public subnets (lab): associate with route table → Internet
resource "azurerm_route_table" "public" {
  count = local.need_vnet ? 1 : 0

  name                = "${var.deployment_name}-rt-public"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_route" "default_internet" {
  count = local.need_vnet ? 1 : 0

  name                = "default-internet"
  resource_group_name = var.resource_group_name
  route_table_name    = azurerm_route_table.public[0].name
  address_prefix      = "0.0.0.0/0"
  next_hop_type       = "Internet"
}

resource "azurerm_subnet_route_table_association" "public" {
  for_each = {
    for k, s in azurerm_subnet.created : k => s
    if contains(local.public_create_keys, k)
  }

  subnet_id      = each.value.id
  route_table_id = azurerm_route_table.public[0].id
}

locals {
  subnet_ids = merge(
    { for k, s in azurerm_subnet.created : k => s.id },
    { for k, s in data.azurerm_subnet.existing : k => s.id }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.subnet_ids["${n.role}@${n.site}"]
      subnet_ids = [local.subnet_ids["${n.role}@${n.site}"]]
      route_table_id = (
        n.ownership == "create" && contains(local.public_create_keys, "${n.role}@${n.site}")
        ? try(azurerm_route_table.public[0].id, null)
        : null
      )
      ownership = n.ownership
    }
  ]
}

output "vnet_id" {
  value = local.vnet_id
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
