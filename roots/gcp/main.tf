terraform {
  required_version = ">= 1.6.0"

  required_providers {
    google = {
      source = "hashicorp/google"
      # Version deliberately unpinned until compatibility testing (VERSIONS.md).
    }
    local = {
      source = "hashicorp/local"
    }
  }

  # V1: local state only (DR-11).
}

provider "google" {
  project = var.gcp_project_id != "" ? var.gcp_project_id : var.admin_boundary_ref
  region  = try(var.site_mapping["primary"].region, null)
  # Auth: gcloud ADC or GOOGLE_APPLICATION_CREDENTIALS — never in tfvars.
}

variable "gcp_project_id" {
  type        = string
  default     = ""
  description = "Optional override; defaults to admin_boundary_ref (GCP project ID)."
}

variable "vpc_cidr" {
  type    = string
  default = "10.40.0.0/16"
}

variable "deployment_name" {
  type = string
}

variable "environment_type" {
  type    = string
  default = "gcp"
}

variable "admin_boundary_ref" {
  type        = string
  description = "GCP project ID (administrative boundary)."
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
  capabilities  = jsondecode(file("${local.repo_root}/modules/providers/gcp/capabilities.json"))
  out_dir       = var.output_dir != "" ? var.output_dir : "${local.repo_root}/out/${var.deployment_name}"
  project_id    = var.gcp_project_id != "" ? var.gcp_project_id : var.admin_boundary_ref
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

module "gcp" {
  source = "../../modules/providers/gcp"

  resolved                 = module.core.resolved
  hostnames                = module.core.hostnames
  node_tags                = module.core.node_tags
  instance_type_hints      = module.core.instance_type_hints
  project_id               = local.project_id
  vpc_cidr                 = var.vpc_cidr
  allow_node_replace       = var.allow_node_replace
  allow_deployment_destroy = var.allow_deployment_destroy
}

module "manifest" {
  source = "../../modules/core/manifest"

  resolved    = module.core.resolved
  provisioned = module.gcp.provisioned
  hostnames   = module.core.hostnames
  advisories  = module.core.advisories
  output_dir  = local.out_dir
  phase       = "post-apply"
}

output "resolved" {
  value = module.core.resolved
}

output "provisioned" {
  value = module.gcp.provisioned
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
