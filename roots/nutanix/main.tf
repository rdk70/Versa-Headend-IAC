terraform {
  required_version = ">= 1.6.0"

  required_providers {
    nutanix = {
      source = "nutanix/nutanix"
      # Unpinned until VERSIONS.md.
    }
    local = {
      source = "hashicorp/local"
    }
  }
}

provider "nutanix" {
  # Auth: NUTANIX_USERNAME / NUTANIX_PASSWORD + endpoint — never tfvars.
  username     = var.nutanix_username
  password     = var.nutanix_password
  endpoint     = var.nutanix_endpoint
  insecure     = var.nutanix_insecure
  wait_timeout = 60
}

variable "nutanix_username" {
  type      = string
  sensitive = true
  default   = ""
}
variable "nutanix_password" {
  type      = string
  sensitive = true
  default   = ""
}
variable "nutanix_endpoint" {
  type        = string
  description = "Prism Central / Element endpoint hostname"
}
variable "nutanix_insecure" {
  type    = bool
  default = true
}
variable "nutanix_cluster_uuid" {
  type = string
}
variable "nutanix_subnet_vlan_base" {
  type    = number
  default = 100
}

variable "deployment_name" { type = string }
variable "environment_type" {
  type    = string
  default = "nutanix"
}
variable "admin_boundary_ref" {
  type        = string
  description = "Prism cluster UUID or PC UUID (administrative boundary)."
}
variable "profile" { type = any }
variable "release_family" { type = string }
variable "fips_mode" {
  type    = bool
  default = false
}
variable "site_mapping" { type = map(any) }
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
  capabilities  = jsondecode(file("${local.repo_root}/modules/providers/nutanix/capabilities.json"))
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

module "nutanix" {
  source = "../../modules/providers/nutanix"

  resolved                 = module.core.resolved
  hostnames                = module.core.hostnames
  node_tags                = module.core.node_tags
  cluster_uuid             = var.nutanix_cluster_uuid
  subnet_vlan_base         = var.nutanix_subnet_vlan_base
  allow_node_replace       = var.allow_node_replace
  allow_deployment_destroy = var.allow_deployment_destroy
}

module "manifest" {
  source = "../../modules/core/manifest"

  resolved    = module.core.resolved
  provisioned = module.nutanix.provisioned
  hostnames   = module.core.hostnames
  advisories  = module.core.advisories
  output_dir  = local.out_dir
  phase       = "post-apply"
}

output "resolved" { value = module.core.resolved }
output "provisioned" { value = module.nutanix.provisioned }
output "manifest_path" { value = module.manifest.manifest_path }
output "inventory_path" { value = module.manifest.inventory_path }
output "report_path" { value = module.manifest.report_path }
output "advisories" { value = module.core.advisories }
