# Nutanix AHV provider — consumes resolved, emits provisioned
# Candidate: nutanix/nutanix (DR-6). DCI must pre-exist.

variable "resolved" { type = any }
variable "hostnames" {
  type    = map(string)
  default = {}
}
variable "node_tags" {
  type    = map(map(string))
  default = {}
}
variable "cluster_uuid" {
  type        = string
  description = "Nutanix cluster UUID"
}
variable "subnet_vlan_base" {
  type        = number
  default     = 100
  description = "Starting VLAN id when creating subnets (lab)"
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
    cluster    = coalesce(try(local.primary_site.physical.cluster, null), var.cluster_uuid)
    datacenter = try(local.primary_site.physical.datacenter, null)
    host       = try(local.primary_site.physical.host, null)
  }
}

module "preflight" {
  source   = "./preflight"
  resolved = var.resolved
}

module "network" {
  source = "./network"

  resolved         = var.resolved
  cluster_uuid     = var.cluster_uuid
  subnet_vlan_base = var.subnet_vlan_base
  deployment_name  = var.resolved.deployment.name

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
  cluster_uuid       = var.cluster_uuid
  subnet_uuids       = module.network.subnet_uuids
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
