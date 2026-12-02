# AWS provider layer — consumes resolved, emits provisioned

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

variable "vpc_cidr" {
  type        = string
  description = "VPC CIDR when creating networks (must encompass create-mode subnet CIDRs)"
  default     = "10.20.0.0/16"
}

variable "allow_node_replace" {
  type        = bool
  default     = false
  description = "Operator intent for node replace (see docs/lifecycle.md). Does not toggle prevent_destroy."
}

variable "allow_deployment_destroy" {
  type        = bool
  default     = false
  description = "Operator intent for full destroy (see docs/lifecycle.md). Does not toggle prevent_destroy."
}

locals {
  primary_site = [for s in var.resolved.sites : s if s.logical == "primary"][0]
  region       = local.primary_site.physical.region
  zone         = local.primary_site.physical.zone
}

module "preflight" {
  source = "./preflight"

  resolved = var.resolved
}

module "network" {
  source = "./network"

  resolved        = var.resolved
  vpc_cidr        = var.vpc_cidr
  deployment_name = var.resolved.deployment.name
  zone            = local.zone
  tags            = try(var.resolved.deployment.tags, {})

  depends_on = [module.preflight]
}

module "security" {
  source = "./security"

  resolved        = var.resolved
  vpc_id          = module.network.vpc_id
  deployment_name = var.resolved.deployment.name
  tags            = try(var.resolved.deployment.tags, {})
}

module "publish" {
  source = "./publish"

  resolved        = var.resolved
  deployment_name = var.resolved.deployment.name
  tags            = try(var.resolved.deployment.tags, {})
}

module "compute" {
  source = "./compute"

  resolved                      = var.resolved
  hostnames                     = var.hostnames
  node_tags                     = var.node_tags
  instance_type_hints           = var.instance_type_hints
  subnet_ids                    = module.network.subnet_ids
  security_group_ids            = module.security.security_group_ids
  eip_allocation_ids            = module.publish.eip_allocation_ids
  controller_wan_allocation_ids = module.publish.controller_wan_allocation_ids
  controller_wan_public_ips     = module.publish.controller_wan_public_ips

  icmp_internal_security_group_id = module.security.icmp_internal_security_group_id
  eip_public_ips                  = module.publish.eip_public_ips
  deployment_name                 = var.resolved.deployment.name
  zone                            = local.zone
  region                          = local.region
  allow_node_replace              = var.allow_node_replace

  depends_on = [module.preflight]
}

module "connectivity" {
  source = "./connectivity"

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

output "vpc_id" {
  value = module.network.vpc_id
}
