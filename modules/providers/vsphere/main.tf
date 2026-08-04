# vSphere provider — consumes resolved, emits provisioned
# Candidate: hashicorp/vsphere (DR-6). DCI must pre-exist.

variable "resolved" { type = any }
variable "hostnames" {
  type    = map(string)
  default = {}
}
variable "node_tags" {
  type    = map(map(string))
  default = {}
}
variable "datacenter" {
  type        = string
  description = "vSphere datacenter name"
}
variable "cluster" {
  type        = string
  description = "Compute cluster name"
}
variable "datastore" {
  type        = string
  description = "Datastore for VM disks"
}
variable "folder" {
  type    = string
  default = ""
}
variable "resource_pool" {
  type        = string
  default     = ""
  description = "Optional resource pool path; empty = cluster root pool"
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
    datacenter = coalesce(try(local.primary_site.physical.datacenter, null), var.datacenter)
    cluster    = coalesce(try(local.primary_site.physical.cluster, null), var.cluster)
    host       = try(local.primary_site.physical.host, null)
  }
}

module "preflight" {
  source   = "./preflight"
  resolved = var.resolved
}

module "network" {
  source = "./network"

  resolved        = var.resolved
  datacenter      = local.placement.datacenter
  deployment_name = var.resolved.deployment.name

  depends_on = [module.preflight]
}

module "security" {
  source          = "./security"
  resolved        = var.resolved
  deployment_name = var.resolved.deployment.name
}

module "publish" {
  source   = "./publish"
  resolved = var.resolved
}

module "compute" {
  source = "./compute"

  resolved           = var.resolved
  hostnames          = var.hostnames
  node_tags          = var.node_tags
  datacenter         = local.placement.datacenter
  cluster            = local.placement.cluster
  datastore          = var.datastore
  folder             = var.folder
  resource_pool      = var.resource_pool
  network_ids        = module.network.network_ids
  network_names      = module.network.network_names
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
