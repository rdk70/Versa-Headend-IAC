# modules/core — provider-neutral resolve path
#
# Submodules: profile-loader → validation → topology-resolver → naming
# Output: `resolved` conforming to schemas/resolved.schema.json
#
# Manifest assembly lives in modules/core/manifest (separate call from the root).

variable "profiles_root" {
  type        = string
  description = "Absolute or root-relative path to profiles/catalog"
}

variable "sizing_root" {
  type        = string
  description = "Absolute or root-relative path to profiles/sizing"
}

variable "capabilities" {
  type        = any
  description = "Provider capabilities.json object (schemas/capabilities.schema.json)"
}

variable "deployment_name" {
  type = string
}

variable "environment_type" {
  type = string
}

variable "admin_boundary_ref" {
  type = string
}

variable "profile" {
  type = any
  # { name, version } or { custom_profile_path, custom_acknowledged }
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

module "profile_loader" {
  source = "./profile-loader"

  profiles_root = var.profiles_root
  sizing_root   = var.sizing_root
  profile       = var.profile
}

module "validation" {
  source = "./validation"

  profile              = module.profile_loader.profile
  sizing               = module.profile_loader.sizing
  capabilities         = var.capabilities
  environment_type     = var.environment_type
  release_family       = var.release_family
  fips_mode            = var.fips_mode
  site_mapping         = var.site_mapping
  networks             = var.networks
  images               = var.images
  public_exposure      = var.public_exposure
  ansible_runner_cidrs = var.ansible_runner_cidrs
}

module "topology" {
  source = "./topology-resolver"

  profile              = module.validation.profile
  sizing               = module.profile_loader.sizing
  deployment_name      = var.deployment_name
  environment_type     = var.environment_type
  admin_boundary_ref   = var.admin_boundary_ref
  release_family       = var.release_family
  fips_mode            = var.fips_mode
  site_mapping         = var.site_mapping
  networks             = var.networks
  images               = var.images
  public_exposure      = var.public_exposure
  ansible_runner_cidrs = var.ansible_runner_cidrs
  tags                 = var.tags
}

module "naming" {
  source = "./naming"

  deployment_name = var.deployment_name
  tags            = var.tags
  nodes           = module.topology.nodes_raw
}

locals {
  resolved = merge(module.topology.resolved_without_hostnames, {
    nodes = module.naming.nodes
  })
}

output "resolved" {
  description = "Provider-neutral resolved intent (schemas/resolved.schema.json)"
  value       = local.resolved
}

output "hostnames" {
  description = "Node id → hostname (used by provider + manifest; not part of resolved schema)"
  value       = module.naming.hostnames
}

output "node_tags" {
  description = "Node id → tags"
  value       = module.naming.node_tags
}

output "instance_type_hints" {
  description = "Node id → AWS instance type hint from sizing ref (provider-only)"
  value       = module.topology.instance_type_hints
}

output "advisories" {
  description = "Advisory notices (AR-*) for the report"
  value       = module.validation.advisories
}
