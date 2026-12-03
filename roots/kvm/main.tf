terraform {
  required_version = ">= 1.6.0"

  required_providers {
    libvirt = {
      source = "dmacvicar/libvirt"
      # Version deliberately unpinned until compatibility testing (VERSIONS.md).
    }
    local = {
      source = "hashicorp/local"
    }
  }

  # V1: local state only (DR-11).
}

provider "libvirt" {
  uri = var.libvirt_uri
  # Remote host only. Auth via SSH keys / agent — never put passwords in tfvars.
}

variable "libvirt_uri" {
  type        = string
  description = "Remote libvirt URI. Required form: qemu+ssh://user@host/system (or qemu+tcp://...). Local qemu:///system is not supported."

  validation {
    condition     = can(regex("^qemu\\+(ssh|tcp)://", var.libvirt_uri))
    error_message = "KVM assumes a remote hypervisor. Set libvirt_uri to qemu+ssh://user@host/system (or qemu+tcp://...), not qemu:///system."
  }
}

variable "libvirt_pool" {
  type    = string
  default = "default"
}

variable "deployment_name" {
  type = string
}

variable "environment_type" {
  type    = string
  default = "kvm"
}

variable "admin_boundary_ref" {
  type        = string
  description = "Hypervisor/host identity (hostname, cluster id, etc.)"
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

locals {
  repo_root     = abspath("${path.module}/../..")
  profiles_root = "${local.repo_root}/profiles/catalog"
  sizing_root   = "${local.repo_root}/profiles/sizing"
  capabilities  = jsondecode(file("${local.repo_root}/modules/providers/kvm/capabilities.json"))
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

module "kvm" {
  source = "../../modules/providers/kvm"

  resolved                 = module.core.resolved
  hostnames                = module.core.hostnames
  node_tags                = module.core.node_tags
  pool_name                = var.libvirt_pool
  allow_node_replace       = var.allow_node_replace
  allow_deployment_destroy = var.allow_deployment_destroy
}

module "manifest" {
  source = "../../modules/core/manifest"

  resolved    = module.core.resolved
  provisioned = module.kvm.provisioned
  hostnames   = module.core.hostnames
  advisories  = module.core.advisories
  output_dir  = local.out_dir
  phase       = "post-apply"
}

output "resolved" {
  value = module.core.resolved
}

output "provisioned" {
  value = module.kvm.provisioned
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
