# Azure provider layer — consumes resolved, emits provisioned

variable "resolved" {
  type        = any
  description = "Resolved intent from modules/core"
}

variable "hostnames" {
  type    = map(string)
  default = {}
}

variable "node_tags" {
  type    = map(map(string))
  default = {}
}

variable "instance_type_hints" {
  type    = map(string)
  default = {}
}

variable "vnet_cidr" {
  type        = string
  description = "VNet CIDR when creating networks (must encompass create-mode subnet CIDRs)"
  default     = "10.20.0.0/16"
}

variable "resource_group_name" {
  type        = string
  default     = ""
  description = "Optional existing RG name; empty = create <deployment>-rg"
}

variable "allow_node_replace" {
  type    = bool
  default = false
}

variable "allow_deployment_destroy" {
  type    = bool
  default = false
}

locals {
  primary_site = [for s in var.resolved.sites : s if s.logical == "primary"][0]
  location     = local.primary_site.physical.region
  # Azure AZ number as string "1"|"2"|"3" (site_mapping.zone)
  zone = try(tostring(local.primary_site.physical.zone), null)

  rg_name = var.resource_group_name != "" ? var.resource_group_name : "${var.resolved.deployment.name}-rg"
}

resource "azurerm_resource_group" "this" {
  count = var.resource_group_name == "" ? 1 : 0

  name     = local.rg_name
  location = local.location
  tags     = try(var.resolved.deployment.tags, {})
}

locals {
  resource_group_name = var.resource_group_name != "" ? var.resource_group_name : azurerm_resource_group.this[0].name
  location_effective  = var.resource_group_name != "" ? local.location : azurerm_resource_group.this[0].location
}

module "preflight" {
  source = "./preflight"

  resolved = var.resolved
}

module "network" {
  source = "./network"

  resolved            = var.resolved
  vnet_cidr           = var.vnet_cidr
  deployment_name     = var.resolved.deployment.name
  resource_group_name = local.resource_group_name
  location            = local.location_effective
  tags                = try(var.resolved.deployment.tags, {})

  depends_on = [module.preflight]
}

module "security" {
  source = "./security"

  resolved            = var.resolved
  deployment_name     = var.resolved.deployment.name
  resource_group_name = local.resource_group_name
  location            = local.location_effective
  tags                = try(var.resolved.deployment.tags, {})
}

module "publish" {
  source = "./publish"

  resolved            = var.resolved
  deployment_name     = var.resolved.deployment.name
  resource_group_name = local.resource_group_name
  location            = local.location_effective
  zone                = local.zone
  tags                = try(var.resolved.deployment.tags, {})
}

module "compute" {
  source = "./compute"

  resolved            = var.resolved
  hostnames           = var.hostnames
  node_tags           = var.node_tags
  instance_type_hints = var.instance_type_hints
  subnet_ids          = module.network.subnet_ids
  nsg_ids             = module.security.nsg_ids
  public_ip_ids       = module.publish.public_ip_ids
  public_ips          = module.publish.public_ips
  deployment_name     = var.resolved.deployment.name
  resource_group_name = local.resource_group_name
  location            = local.location_effective
  zone                = local.zone
  allow_node_replace  = var.allow_node_replace

  depends_on = [module.preflight]
}

module "connectivity" {
  source   = "./connectivity"
  resolved = var.resolved
}

locals {
  provisioned = {
    schema_version = "1.0"
    nodes          = module.compute.provisioned_nodes
    networks       = module.network.provisioned_networks
    connectivity   = module.connectivity.connectivity
    public_endpoints = [
      for pe in module.publish.public_endpoints : {
        node      = pe.node
        public_ip = pe.public_ip
        port      = 443
      }
    ]
  }
}

output "provisioned" {
  value = local.provisioned
}

output "resource_group_name" {
  value = local.resource_group_name
}

output "vnet_id" {
  value = module.network.vnet_id
}
