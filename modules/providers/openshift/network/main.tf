variable "resolved" { type = any }
variable "namespace" { type = string }
variable "deployment_name" { type = string }

locals {
  create_nets   = [for n in var.resolved.networks : n if n.ownership == "create"]
  existing_nets = [for n in var.resolved.networks : n if n.ownership == "use_existing"]
}

# Multus NetworkAttachmentDefinition for create-mode networks (bridge CNI lab).
resource "kubernetes_manifest" "nad" {
  for_each = {
    for n in local.create_nets : "${n.role}@${n.site}" => n
  }

  manifest = {
    apiVersion = "k8s.cni.cncf.io/v1"
    kind       = "NetworkAttachmentDefinition"
    metadata = {
      name      = lower(replace("${var.deployment_name}-${each.key}", "/[^a-z0-9-]/", "-"))
      namespace = var.namespace
    }
    spec = {
      config = jsonencode({
        cniVersion = "0.3.1"
        type       = "bridge"
        bridge     = "br-${lower(each.value.role)}"
        ipam = {
          type = "static"
          addresses = [{
            address = each.value.cidr
          }]
        }
      })
    }
  }
}

locals {
  network_names = merge(
    { for k, m in kubernetesphere_manifest.nad : k => m.manifest.metadata.name },
    { for n in local.existing_nets : "${n.role}@${n.site}" => n.existing_ref }
  )

  provisioned_networks = [
    for n in var.resolved.networks : {
      role       = n.role
      network_id = local.network_names["${n.role}@${n.site}"]
      ownership  = n.ownership
    }
  ]
}

output "network_names" { value = local.network_names }
output "provisioned_networks" { value = local.provisioned_networks }
