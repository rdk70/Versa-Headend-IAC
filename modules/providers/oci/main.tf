# OCI provider layer — consumes resolved, emits provisioned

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

variable "compartment_id" {
  type        = string
  description = "OCI compartment OCID for resources"
}

variable "vcn_cidr" {
  type    = string
  default = "10.50.0.0/16"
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
  # OCI: availability_domain name or index string in site_mapping.zone
  availability_domain = try(tostring(local.primary_site.physical.zone), null)
}

module "preflight" {
  source         = "./preflight"
  resolved       = var.resolved
  compartment_id = var.compartment_id
}

module "network" {
  source = "./network"

  resolved        = var.resolved
  compartment_id  = var.compartment_id
  vcn_cidr        = var.vcn_cidr
  deployment_name = var.resolved.deployment.name
  freeform_tags   = try(var.resolved.deployment.tags, {})

  depends_on = [module.preflight]
}

module "security" {
  source = "./security"

  resolved        = var.resolved
  compartment_id  = var.compartment_id
  vcn_id          = module.network.vcn_id
  vcn_cidr        = var.vcn_cidr
  deployment_name = var.resolved.deployment.name
  freeform_tags   = try(var.resolved.deployment.tags, {})
}

module "publish" {
  source = "./publish"

  resolved        = var.resolved
  compartment_id  = var.compartment_id
  deployment_name = var.resolved.deployment.name
  freeform_tags   = try(var.resolved.deployment.tags, {})
}

module "compute" {
  source = "./compute"

  resolved            = var.resolved
  hostnames           = var.hostnames
  node_tags           = var.node_tags
  instance_type_hints = var.instance_type_hints
  compartment_id      = var.compartment_id
  availability_domain = local.availability_domain
  subnet_ids          = module.network.subnet_ids
  nsg_ids             = module.security.nsg_ids
  public_ip_ids       = module.publish.public_ip_ids
  public_ips          = module.publish.public_ips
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
      for n in module.compute.provisioned_nodes : {
        node      = n.id
        public_ip = [for i in n.interfaces : i.public_ip if try(i.public_ip, null) != null][0]
        port      = 443
      }
      if length([for i in n.interfaces : i if try(i.public_ip, null) != null]) > 0
    ]
  }
}

output "provisioned" {
  value = local.provisioned
}

output "vcn_id" {
  value = module.network.vcn_id
}
