# GCP provider layer — consumes resolved, emits provisioned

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

variable "project_id" {
  type        = string
  description = "GCP project ID (usually same as admin_boundary_ref)"
}

variable "vpc_cidr" {
  type        = string
  description = "VPC CIDR when creating networks (must encompass create-mode subnet CIDRs)"
  default     = "10.40.0.0/16"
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
  region       = local.primary_site.physical.region
  zone         = try(tostring(local.primary_site.physical.zone), null)
}

module "preflight" {
  source   = "./preflight"
  resolved = var.resolved
  project  = var.project_id
  region   = local.region
}

module "network" {
  source = "./network"

  resolved        = var.resolved
  project         = var.project_id
  region          = local.region
  vpc_cidr        = var.vpc_cidr
  deployment_name = var.resolved.deployment.name
  labels          = try(var.resolved.deployment.tags, {})

  depends_on = [module.preflight]
}

module "security" {
  source = "./security"

  resolved          = var.resolved
  project           = var.project_id
  network_self_link = module.network.network_self_link
  deployment_name   = var.resolved.deployment.name
}

module "publish" {
  source = "./publish"

  resolved        = var.resolved
  project         = var.project_id
  region          = local.region
  deployment_name = var.resolved.deployment.name
  labels          = try(var.resolved.deployment.tags, {})
}

module "compute" {
  source = "./compute"

  resolved            = var.resolved
  hostnames           = var.hostnames
  node_tags           = var.node_tags
  instance_type_hints = var.instance_type_hints
  project             = var.project_id
  zone                = local.zone
  region              = local.region
  subnet_self_links   = module.network.subnet_self_links
  network_tags        = module.security.network_tags
  external_ip_addrs   = module.publish.external_ips
  deployment_name     = var.resolved.deployment.name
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

output "network_self_link" {
  value = module.network.network_self_link
}
