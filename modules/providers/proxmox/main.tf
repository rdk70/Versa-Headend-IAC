# Proxmox VE provider — consumes resolved, emits provisioned
# Candidate provider: bpg/proxmox (DR-6 / Rev2 §10).
# Bridges: create (software bridge, no ports) or use_existing.
# Inter-site DCI must pre-exist.

variable "resolved" {
  type = any
}

variable "hostnames" {
  type    = map(string)
  default = {}
}

variable "node_tags" {
  type    = map(map(string))
  default = {}
}

variable "node_name" {
  type        = string
  description = "Proxmox node (hypervisor) name, e.g. pve"
}

variable "proxmox_endpoint" {
  type        = string
  description = "Proxmox API URL for preflight bridge CIDR checks"
}

variable "proxmox_username" {
  type    = string
  default = "root@pam"
}

variable "proxmox_insecure" {
  type    = bool
  default = true
}

variable "datastore_id" {
  type        = string
  default     = "local-lvm"
  description = "Datastore for VM disks"
}

variable "vm_id_base" {
  type        = number
  default     = 2000
  description = "Starting VMID; nodes get vm_id_base + dependency_order + index"
}

variable "allow_node_replace" {
  type    = bool
  default = false
}

variable "allow_deployment_destroy" {
  type    = bool
  default = false
}

variable "guest_agent" {
  type        = bool
  default     = false
  description = "Enable QEMU guest agent on VMs so OpenTofu can read actual guest IPs for Ansible."
}

variable "wait_for_guest_ip" {
  type        = bool
  default     = false
  description = "Wait for guest-agent IPv4 after VM start. Disable if the image lacks qemu-guest-agent."
}

variable "disk_gb" {
  type        = map(number)
  default     = {}
  description = "Optional disk size overrides (GB) keyed by node id or component_type; must be >= qcow2 virtual size."
}

locals {
  primary_site = [for s in var.resolved.sites : s if s.logical == "primary"][0]
  placement = {
    host       = coalesce(try(local.primary_site.physical.host, null), var.node_name)
    cluster    = try(local.primary_site.physical.cluster, null)
    datacenter = try(local.primary_site.physical.datacenter, null)
  }
}

module "preflight" {
  source    = "./preflight"
  resolved  = var.resolved
  node_name = var.node_name

  proxmox_endpoint = var.proxmox_endpoint
  proxmox_username = var.proxmox_username
  proxmox_insecure = var.proxmox_insecure
}

module "network" {
  source    = "./network"
  resolved  = var.resolved
  node_name = var.node_name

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
  bridges            = module.network.bridges
  node_name          = var.node_name
  datastore_id       = var.datastore_id
  vm_id_base         = var.vm_id_base
  deployment_name    = var.resolved.deployment.name
  placement          = local.placement
  allow_node_replace = var.allow_node_replace
  guest_agent        = var.guest_agent
  wait_for_guest_ip  = var.wait_for_guest_ip
  disk_gb            = var.disk_gb

  depends_on = [module.preflight, module.network]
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
