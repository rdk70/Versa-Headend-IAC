variable "deployment_name" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "nodes" {
  type = any
}

locals {
  hostnames = {
    for n in var.nodes : n.id => "${var.deployment_name}-${n.id}"
  }

  node_tags = {
    for n in var.nodes : n.id => merge(var.tags, {
      "versa:deployment" = var.deployment_name
      "versa:component"  = n.component_type
      "versa:site"       = n.site
      "versa:role"       = n.app_role
      "Name"             = "${var.deployment_name}-${n.id}"
    })
  }

  nodes = [
    for n in var.nodes : merge(
      {
        id             = n.id
        component_type = n.component_type
        app_role       = n.app_role
        arbiter        = n.arbiter
        cluster        = n.cluster
        site           = n.site
        failure_domain = n.failure_domain
        sizing         = n.sizing
        image_ref = {
          for k, v in n.image_ref : k => v if v != null
        }
        interfaces       = n.interfaces
        dependency_order = n.dependency_order
      },
      try(n.personality, null) != null ? { personality = n.personality } : {},
      try(n.vms_personality, null) != null ? { vms_personality = n.vms_personality } : {}
    )
  ]
}

output "nodes" {
  value = local.nodes
}

output "hostnames" {
  value = local.hostnames
}

output "node_tags" {
  value = local.node_tags
}
