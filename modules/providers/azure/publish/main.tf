variable "resolved" { type = any }
variable "deployment_name" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "zone" {
  type    = string
  default = null
}
variable "tags" { type = map(string) }

locals {
  pip_targets = {
    for pe in try(var.resolved.public_endpoints, []) :
    pe.node => pe
  }
}

resource "azurerm_public_ip" "node" {
  for_each = local.pip_targets

  name                = "${var.deployment_name}-${each.key}-pip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = var.zone != null && var.zone != "" ? [var.zone] : null
  tags = merge(var.tags, {
    "versa:node" = each.key
  })
}

output "public_ip_ids" {
  value = { for k, p in azurerm_public_ip.node : k => p.id }
}

output "public_ips" {
  value = { for k, p in azurerm_public_ip.node : k => p.ip_address }
}

output "public_endpoints" {
  value = [
    for node, p in azurerm_public_ip.node : {
      node      = node
      public_ip = p.ip_address
      port      = 443
    }
  ]
}
