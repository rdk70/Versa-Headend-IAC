# OpenShift / KubeVirt provider — consumes resolved, emits provisioned
# Cluster must pre-exist. DCI must pre-exist. Uses kubernetesphere_manifest for VMs.

variable "resolved" { type = any }
variable "hostnames" {
  type    = map(string)
  default = {}
}
variable "node_tags" {
  type    = map(map(string))
  default = {}
}
variable "namespace" {
  type        = string
  default     = "versa-headend"
  description = "OpenShift project / namespace for VirtualMachines"
}
variable "storage_class" {
  type    = string
  default = "ocs-storagecluster-ceph-rbd"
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
    cluster    = try(local.primary_site.physical.cluster, null)
    datacenter = try(local.primary_site.physical.datacenter, null)
    host       = try(local.primary_site.physical.host, null)
  }
}

module "preflight" {
  source    = "./preflight"
  resolved  = var.resolved
  namespace = var.namespace
}

module "network" {
  source = "./network"

  resolved        = var.resolved
  namespace       = var.namespace
  deployment_name = var.resolved.deployment.name

  depends_on = [module.preflight]
}

module "security" {
  source          = "./security"
  resolved        = var.resolved
  deployment_name = var.resolved.deployment.name
  namespace       = var.namespace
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
  namespace          = var.namespace
  storage_class      = var.storage_class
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
