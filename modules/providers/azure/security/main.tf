variable "resolved" { type = any }
variable "deployment_name" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "tags" { type = map(string) }

locals {
  component_types = distinct([for n in var.resolved.nodes : n.component_type])
  runner_cidrs    = var.resolved.admin_access.ansible_runner_cidrs
  ssh_public      = var.resolved.admin_access.ssh_public_enabled
  admin_cidrs     = try(var.resolved.admin_access.admin_cidrs, [])
}

resource "azurerm_network_security_group" "component" {
  for_each = toset(local.component_types)

  name                = "${var.deployment_name}-nsg-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags = merge(var.tags, {
    "versa:component" = each.key
  })
}

resource "azurerm_network_security_rule" "https_public" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter", "concerto", "concerto_arbiter"], t)
  }

  name                        = "https-public"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "443"
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.component[each.key].name
}

resource "azurerm_network_security_rule" "ansible_ssh_director" {
  for_each = length(local.runner_cidrs) > 0 ? {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter"], t)
  } : {}

  name                        = "ansible-ssh"
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "22"
  source_address_prefixes     = local.runner_cidrs
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.component[each.key].name
}

resource "azurerm_network_security_rule" "admin_ssh" {
  for_each = local.ssh_public ? {
    for t in local.component_types : t => t
    if contains(["director", "director_arbiter"], t)
  } : {}

  name                        = "admin-ssh"
  priority                    = 120
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "22"
  source_address_prefixes     = local.admin_cidrs
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.component[each.key].name
}

resource "azurerm_network_security_rule" "headend_mesh" {
  for_each = toset(local.component_types)

  name                        = "headend-mesh-vnet"
  priority                    = 200
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "VirtualNetwork"
  destination_address_prefix  = "VirtualNetwork"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.component[each.key].name
}

resource "azurerm_network_security_rule" "controller_wan_udp" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  name                        = "vxlan-wan"
  priority                    = 130
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Udp"
  source_port_range           = "*"
  destination_port_range      = "4790"
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.component[each.key].name
}

resource "azurerm_network_security_rule" "controller_ike" {
  for_each = {
    for t in local.component_types : t => t
    if contains(["controller", "hub_controller", "sase_gateway"], t)
  }

  name                        = "ike"
  priority                    = 131
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Udp"
  source_port_range           = "*"
  destination_port_ranges     = ["500", "4500"]
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.component[each.key].name
}

# Associate NSG with every subnet that hosts that component's interfaces (lab: all subnets get all NSGs via NIC association instead)
# NIC-level association is done in compute.

output "nsg_ids" {
  value = { for k, n in azurerm_network_security_group.component : k => n.id }
}
