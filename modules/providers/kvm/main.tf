# KVM (libvirt) provider — consumes resolved, emits provisioned
# Candidate provider: dmacvicar/libvirt (DR-6 / Rev2 §10).
# Inter-site DCI cannot be created here — must pre-exist (capabilities.intersite).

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

variable "pool_name" {
  type        = string
  default     = "default"
  description = "libvirt storage pool for volumes"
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
  placement = {
    host       = try(local.primary_site.physical.host, null)
    cluster    = try(local.primary_site.physical.cluster, null)
    datacenter = try(local.primary_site.physical.datacenter, null)
  }
}

module "preflight" {
  source   = "./preflight"
  resolved = var.resolved
}

module "network" {
  source = "./network"

  resolved        = var.resolved
  deployment_name = var.resolved.deployment.name
  tags            = try(var.resolved.deployment.tags, {})

  depends_on = [module.preflight]
}

module "security" {
  source = "./security"

  resolved        = var.resolved
  deployment_name = var.resolved.deployment.name
}

module "publish" {
  source = "./publish"

  resolved = var.resolved
}

module "compute" {
  source = "./compute"

  resolved           = var.resolved
  hostnames          = var.hostnames
  node_tags          = var.node_tags
  network_names      = module.network.network_names
  network_ids        = module.network.network_ids
  pool_name          = var.pool_name
  deployment_name    = var.resolved.deployment.name
  placement          = local.placement
  allow_node_replace = var.allow_node_replace

  depends_on = [module.preflight]
}

module "connectivity" {
  source   = "./connectivity"
  resolved = var.resolved
}

locals {
  provisioned = {
    schema_version   = "1.0"
    nodes            = module.compute.provisioned_nodes
    networks         = module.network.provisioned_networks
    connectivity     = module.connectivity.connectivity
    public_endpoints = module.publish.public_endpoints
  }
}

output "provisioned" {
  value = local.provisioned
}

output "network_names" {
  value = module.network.network_names
}
