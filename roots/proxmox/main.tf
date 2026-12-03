terraform {
  required_version = ">= 1.6.0"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # Version deliberately unpinned until compatibility testing (VERSIONS.md).
    }
    local = {
      source = "hashicorp/local"
    }
    external = {
      source = "hashicorp/external"
    }
  }

  # V1: local state only (DR-11).
}

provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = var.proxmox_insecure
  username = var.proxmox_username
  password = var.proxmox_password
  # Password is sensitive — never put it in tfvars. Use the prompt helper
  # (scripts/proxmox-plan.ps1) or set TF_VAR_proxmox_password / PROXMOX_VE_PASSWORD.
  ssh {
    agent    = true
    username = var.proxmox_ssh_username
  }
}

variable "proxmox_endpoint" {
  type        = string
  description = "Remote Proxmox API URL, e.g. https://pve.example.com:8006/"

  validation {
    condition     = can(regex("^https://.+", var.proxmox_endpoint))
    error_message = "proxmox_endpoint must be an https:// URL (remote API). Do not use a local socket."
  }
}

variable "proxmox_username" {
  type        = string
  default     = "root@pam"
  description = "Proxmox API username with realm (e.g. root@pam)."
}

variable "proxmox_password" {
  type        = string
  sensitive   = true
  description = "Proxmox API password. Do not store in tfvars — prompt via scripts/proxmox-plan.ps1 or TF_VAR_proxmox_password."
}

variable "proxmox_insecure" {
  type        = bool
  default     = true
  description = "Allow self-signed TLS on the Proxmox API (common in labs)."
}

variable "proxmox_ssh_username" {
  type        = string
  default     = "root"
  description = "SSH user for provider file operations (agent-based auth)."
}

variable "proxmox_node" {
  type        = string
  description = "Proxmox node name (e.g. pve)"
}

variable "proxmox_datastore" {
  type    = string
  default = "local-lvm"
}

variable "vm_id_base" {
  type    = number
  default = 2000
}

variable "deployment_name" {
  type = string
}

variable "environment_type" {
  type    = string
  default = "proxmox"
}

variable "admin_boundary_ref" {
  type        = string
  description = "Cluster/host label for the manifest"
}

variable "profile" {
  type = any
}

variable "release_family" {
  type = string
}

variable "fips_mode" {
  type    = bool
  default = false
}

variable "site_mapping" {
  type = map(any)
}

variable "networks" {
  type = map(object({
    ownership    = string
    cidr         = optional(string)
    existing_ref = optional(string)
    public       = optional(bool)
    gateway      = optional(string)
  }))
  default = {}
}

variable "images" {
  type    = map(any)
  default = {}
}

variable "public_exposure" {
  type    = any
  default = {}
}

variable "ansible_runner_cidrs" {
  type    = list(string)
  default = []
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "output_dir" {
  type    = string
  default = ""
}

variable "allow_node_replace" {
  type    = bool
  default = false
}

variable "allow_deployment_destroy" {
  type    = bool
  default = false
}

variable "proxmox_guest_agent" {
  type        = bool
  default     = false
  description = "Enable QEMU guest agent (Versa qcow2 usually lacks it). Set true only if the image runs qemu-guest-agent."
}

variable "proxmox_wait_for_guest_ip" {
  type        = bool
  default     = false
  description = "Wait for guest-agent IPv4 after start. Requires proxmox_guest_agent=true and agent in the guest."
}

variable "proxmox_disk_gb" {
  type        = map(number)
  default     = {}
  description = "Disk size overrides (GB) by node id or component_type. Must be >= qcow2 virtual size (see qemu-img info on the Proxmox host)."
}

locals {
  repo_root     = abspath("${path.module}/../..")
  profiles_root = "${local.repo_root}/profiles/catalog"
  sizing_root   = "${local.repo_root}/profiles/sizing"
  capabilities  = jsondecode(file("${local.repo_root}/modules/providers/proxmox/capabilities.json"))
  out_dir       = var.output_dir != "" ? var.output_dir : "${local.repo_root}/out/${var.deployment_name}"
}

module "core" {
  source = "../../modules/core"

  profiles_root        = local.profiles_root
  sizing_root          = local.sizing_root
  capabilities         = local.capabilities
  deployment_name      = var.deployment_name
  environment_type     = var.environment_type
  admin_boundary_ref   = var.admin_boundary_ref
  profile              = var.profile
  release_family       = var.release_family
  fips_mode            = var.fips_mode
  site_mapping         = var.site_mapping
  networks             = var.networks
  images               = var.images
  public_exposure      = var.public_exposure
  ansible_runner_cidrs = var.ansible_runner_cidrs
  tags                 = var.tags
}

module "proxmox" {
  source = "../../modules/providers/proxmox"

  resolved                 = module.core.resolved
  hostnames                = module.core.hostnames
  node_tags                = module.core.node_tags
  node_name                = var.proxmox_node
  datastore_id             = var.proxmox_datastore
  vm_id_base               = var.vm_id_base
  proxmox_endpoint         = var.proxmox_endpoint
  proxmox_username         = var.proxmox_username
  proxmox_insecure         = var.proxmox_insecure
  allow_node_replace       = var.allow_node_replace
  allow_deployment_destroy = var.allow_deployment_destroy
  guest_agent              = var.proxmox_guest_agent
  wait_for_guest_ip        = var.proxmox_wait_for_guest_ip
  disk_gb                  = var.proxmox_disk_gb
}

module "manifest" {
  source = "../../modules/core/manifest"

  resolved    = module.core.resolved
  provisioned = module.proxmox.provisioned
  hostnames   = module.core.hostnames
  advisories  = module.core.advisories
  output_dir  = local.out_dir
  phase       = "post-apply"
}

output "resolved" {
  value = module.core.resolved
}

output "provisioned" {
  value = module.proxmox.provisioned
}

output "manifest_path" {
  value = module.manifest.manifest_path
}

output "inventory_path" {
  value = module.manifest.inventory_path
}

output "report_path" {
  value = module.manifest.report_path
}

output "advisories" {
  value = module.core.advisories
}
