terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
      # Version deliberately unpinned until compatibility testing (VERSIONS.md).
    }
    local = {
      source = "hashicorp/local"
    }
    random = {
      source = "hashicorp/random"
    }
  }

  # V1: local state only (DR-11).
}

provider "azurerm" {
  features {
    # Lab applies can leave orphans after partial failures / region moves; allow
    # RG delete to clear nested leftovers instead of failing destroy.
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
  # Auth: az login / ARM_CLIENT_ID+SECRET+TENANT+SUBSCRIPTION / managed identity.
  # Never put secrets in tfvars or this repo.
}

variable "azure_subscription_id" {
  type        = string
  default     = ""
  description = "Optional; otherwise ARM_SUBSCRIPTION_ID / az CLI default subscription."
}

variable "deployment_name" {
  type = string
}

variable "environment_type" {
  type    = string
  default = "azure"
}

variable "admin_boundary_ref" {
  type        = string
  description = "Azure subscription ID (administrative boundary)."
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

variable "vnet_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "azure_resource_group_name" {
  type        = string
  default     = ""
  description = "Optional existing resource group; empty creates <deployment_name>-rg."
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
  capabilities  = jsondecode(file("${local.repo_root}/modules/providers/azure/capabilities.json"))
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

module "azure" {
  source = "../../modules/providers/azure"

  resolved                 = module.core.resolved
  hostnames                = module.core.hostnames
  node_tags                = module.core.node_tags
  instance_type_hints      = module.core.instance_type_hints
  vnet_cidr                = var.vnet_cidr
  resource_group_name      = var.azure_resource_group_name
  allow_node_replace       = var.allow_node_replace
  allow_deployment_destroy = var.allow_deployment_destroy
}

module "manifest" {
  source = "../../modules/core/manifest"

  resolved    = module.core.resolved
  provisioned = module.azure.provisioned
  hostnames   = module.core.hostnames
  advisories  = module.core.advisories
  output_dir  = local.out_dir
  phase       = "post-apply"
}

output "resolved" {
  value = module.core.resolved
}

output "provisioned" {
  value = module.azure.provisioned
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

output "resource_group_name" {
  value = module.azure.resource_group_name
}
