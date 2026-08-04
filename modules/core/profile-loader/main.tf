variable "profiles_root" {
  type = string
}

variable "sizing_root" {
  type = string
}

variable "profile" {
  type = any
}

locals {
  is_custom = try(var.profile.custom_profile_path, null) != null

  catalog_path = local.is_custom ? var.profile.custom_profile_path : (
    fileexists("${var.profiles_root}/${var.profile.name}.yaml")
    ? "${var.profiles_root}/${var.profile.name}.yaml"
    : "${var.profiles_root}/${var.profile.name}.yml"
  )

  profile_raw = yamldecode(file(local.catalog_path))

  # Collect unique sizing_ref values from components
  sizing_refs = distinct([
    for c in local.profile_raw.components : try(c.sizing_ref, "250-cpe")
  ])

  sizing = {
    for ref in local.sizing_refs :
    ref => jsondecode(file("${var.sizing_root}/${ref}.json"))
  }
}

output "profile" {
  value = merge(local.profile_raw, {
    custom = try(local.profile_raw.custom, local.is_custom)
  })
}

output "sizing" {
  value = local.sizing
}

output "profile_path" {
  value = local.catalog_path
}
