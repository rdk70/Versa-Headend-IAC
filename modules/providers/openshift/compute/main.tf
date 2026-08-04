variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "namespace" { type = string }
variable "storage_class" { type = string }
variable "network_names" { type = map(string) }
variable "deployment_name" { type = string }
variable "placement" { type = any }
variable "allow_node_replace" { type = bool }

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  root_gb = {
    for id, n in local.nodes_by_id : id => try([
      for s in n.sizing.storage : s.gb if s.name == "root"
    ][0], try(n.sizing.storage[0].gb, 80))
  }

  ifaces_sorted = {
    for id, n in local.nodes_by_id : id => [
      for key in sort([for i in n.interfaces : format("%02d", i.pos)]) :
      [for x in n.interfaces : x if format("%02d", x.pos) == key][0]
    ]
  }

  vm_name = {
    for id, n in local.nodes_by_id :
    id => lower(replace(lookup(var.hostnames, id, "${var.deployment_name}-${id}"), "/[^a-z0-9-]/", "-"))
  }
}

# DataVolume from HTTP(S) image URL, or containerDisk name in identifier.
resource "kubernetes_manifest" "datavolume" {
  for_each = {
    for id, n in local.nodes_by_id : id => n
    if can(regex("^https?://", n.image_ref.identifier))
  }

  manifest = {
    apiVersion = "cdi.kubevirt.io/v1beta1"
    kind       = "DataVolume"
    metadata = {
      name      = "${local.vm_name[each.key]}-root"
      namespace = var.namespace
    }
    spec = {
      source = {
        http = {
          url = each.value.image_ref.identifier
        }
      }
      pvc = {
        accessModes = ["ReadWriteOnce"]
        resources = {
          requests = {
            storage = "${local.root_gb[each.key]}Gi"
          }
        }
        storageClassName = var.storage_class
      }
    }
  }
}

resource "kubernetes_manifest" "vm" {
  for_each = local.nodes_by_id

  manifest = {
    apiVersion = "kubevirt.io/v1"
    kind       = "VirtualMachine"
    metadata = {
      name      = local.vm_name[each.key]
      namespace = var.namespace
      labels = merge(
        { "app.kubernetes.io/part-of" = var.deployment_name, "versa.io/node" = each.key },
        { for k, v in try(var.node_tags[each.key], {}) : k => v }
      )
    }
    spec = {
      running = true
      template = {
        metadata = {
          labels = {
            "kubevirt.io/domain" = local.vm_name[each.key]
            "versa.io/node"      = each.key
          }
          annotations = {
            "k8s.v1.cni.cncf.io/networks" = join(",", [
              for iface in local.ifaces_sorted[each.key] :
              var.network_names[iface.network]
              if iface.pos > 0
            ])
          }
        }
        spec = {
          domain = {
            cpu = {
              cores = each.value.sizing.cpu
            }
            resources = {
              requests = {
                memory = "${each.value.sizing.memory_gb}Gi"
              }
            }
            devices = {
              disks = concat(
                [{
                  name = "rootdisk"
                  disk = { bus = "virtio" }
                }],
                []
              )
              interfaces = concat(
                [{
                  name       = "default"
                  masquerade = {}
                }],
                [
                  for iface in local.ifaces_sorted[each.key] : {
                    name   = "net${iface.pos}"
                    bridge = {}
                  } if iface.pos > 0
                ]
              )
            }
          }
          networks = concat(
            [{
              name = "default"
              pod  = {}
            }],
            [
              for iface in local.ifaces_sorted[each.key] : {
                name = "net${iface.pos}"
                multus = {
                  networkName = var.network_names[iface.network]
                }
              } if iface.pos > 0
            ]
          )
          volumes = [
            can(regex("^https?://", each.value.image_ref.identifier)) ? {
              name = "rootdisk"
              dataVolume = {
                name = "${local.vm_name[each.key]}-root"
              }
              } : {
              name = "rootdisk"
              containerDisk = {
                image = each.value.image_ref.identifier
              }
            }
          ]
        }
      }
    }
  }

  depends_on = [kubernetes_manifest.datavolume]
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id           = id
      instance_id  = "${var.namespace}/${local.vm_name[id]}"
      hostname     = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [for i in n.interfaces : i.static_ip if i.role == "MGMT"][0]
      placement    = { for k, v in var.placement : k => v if v != null }
      interfaces = [
        for iface in n.interfaces : {
          name       = iface.name
          role       = iface.role
          private_ip = iface.static_ip
          public_ip  = iface.public ? iface.static_ip : null
          network_id = var.network_names[iface.network]
        }
      ]
      security_control_ids = ["openshift-networkpolicy:${var.namespace}"]
    }
  ]
}

output "provisioned_nodes" { value = local.provisioned_nodes }
