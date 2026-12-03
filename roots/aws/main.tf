terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # Version deliberately unpinned until compatibility testing (VERSIONS.md).
    }
    local = {
      source = "hashicorp/local"
    }
  }

  # V1: local state only (DR-11). No backend block = local terraform.tfstate.
}

provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile != "" ? var.aws_profile : null
  # Credentials: AWS SSO / shared config / env vars / instance profile.
  # Never put access keys in tfvars or this repo.
  # Account automation stamps these keys after create. Leave them in place.
  ignore_tags {
    keys = ["CreatedBy", "CreatorRole", "Owner", "duration", "sourceIP"]
  }
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "aws_profile" {
  type        = string
  default     = ""
  description = "Optional named profile from ~/.aws/config (e.g. SSO profile). Empty = default credential chain / AWS_PROFILE env."
}

variable "deployment_name" {
  type = string
}

variable "environment_type" {
  type    = string
  default = "aws"
}

variable "admin_boundary_ref" {
  type = string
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

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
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
  capabilities  = jsondecode(file("${local.repo_root}/modules/providers/aws/capabilities.json"))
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

module "aws" {
  source = "../../modules/providers/aws"

  resolved                 = module.core.resolved
  hostnames                = module.core.hostnames
  node_tags                = module.core.node_tags
  instance_type_hints      = module.core.instance_type_hints
  vpc_cidr                 = var.vpc_cidr
  allow_node_replace       = var.allow_node_replace
  allow_deployment_destroy = var.allow_deployment_destroy
}

module "manifest" {
  source = "../../modules/core/manifest"

  resolved    = module.core.resolved
  provisioned = module.aws.provisioned
  hostnames   = module.core.hostnames
  advisories  = module.core.advisories
  output_dir  = local.out_dir
  phase       = "post-apply"
}

output "resolved" {
  value = module.core.resolved
}

output "provisioned" {
  value = module.aws.provisioned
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
