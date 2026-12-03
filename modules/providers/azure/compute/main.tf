variable "resolved" { type = any }
variable "hostnames" { type = map(string) }
variable "node_tags" { type = map(map(string)) }
variable "instance_type_hints" { type = map(string) }
variable "subnet_ids" { type = map(string) }
variable "nsg_ids" { type = map(string) }
variable "public_ip_ids" { type = map(string) }
variable "public_ips" {
  type    = map(string)
  default = {}
}
variable "deployment_name" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "zone" {
  type    = string
  default = null
}
variable "allow_node_replace" { type = bool }

locals {
  nodes_by_id = { for n in var.resolved.nodes : n.id => n }

  primary_iface = {
    for id, n in local.nodes_by_id : id => [for i in n.interfaces : i if i.pos == 0][0]
  }

  extra_ifaces = {
    for pair in flatten([
      for id, n in local.nodes_by_id : [
        for iface in n.interfaces : {
          key     = "${id}|${iface.pos}"
          node_id = id
          iface   = iface
        } if iface.pos > 0
      ]
    ]) : pair.key => pair
  }

  root_gb = {
    for id, n in local.nodes_by_id : id => try([
      for s in n.sizing.storage : s.gb if s.name == "root"
    ][0], try(n.sizing.storage[0].gb, 80))
  }

  # Map AWS-style sizing hints → Azure VM sizes (lab defaults).
  # Prefer D*s_v3: many subscriptions have DSv3 quota but DSv5 limit 0.
  aws_to_azure = {
    "c5.xlarge"   = "Standard_D4s_v3"
    "c5.2xlarge"  = "Standard_D8s_v3"
    "c5.4xlarge"  = "Standard_D16s_v3"
    "c5n.4xlarge" = "Standard_F16s_v2"
  }

  vm_size = {
    for id, n in local.nodes_by_id : id => (
      try(startswith(var.instance_type_hints[id], "Standard_"), false)
      ? var.instance_type_hints[id]
      : try(
        local.aws_to_azure[var.instance_type_hints[id]],
        n.sizing.cpu >= 16 ? "Standard_D16s_v3" : (
          n.sizing.cpu >= 8 ? "Standard_D8s_v3" : "Standard_D4s_v3"
        )
      )
    )
  }
}

# Platform-only password for azurerm_linux_virtual_machine API (not Versa bootstrap).
# Never outputted. Versa images use their own admin/versa123 (or Concerto 13.1+ default).
resource "random_password" "azure_platform" {
  for_each = local.nodes_by_id

  length           = 24
  special          = true
  override_special = "!@#%^&*()-_=+"
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 1
}

resource "azurerm_network_interface" "primary" {
  for_each = local.nodes_by_id

  name                = "${var.deployment_name}-${each.key}-nic0"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = try(var.node_tags[each.key], {})

  ip_configuration {
    name                          = "ipconfig0"
    subnet_id                     = var.subnet_ids[local.primary_iface[each.key].network]
    private_ip_address_allocation = "Static"
    private_ip_address            = local.primary_iface[each.key].static_ip
    public_ip_address_id          = try(var.public_ip_ids[each.key], null)
    primary                       = true
  }

  dynamic "ip_configuration" {
    for_each = { for s in try(local.primary_iface[each.key].secondary_ips, []) : s.purpose => s }
    content {
      name                          = "ipconfig-${ip_configuration.key}"
      subnet_id                     = var.subnet_ids[local.primary_iface[each.key].network]
      private_ip_address_allocation = "Static"
      private_ip_address            = ip_configuration.value.ip
      primary                       = false
    }
  }
}

resource "azurerm_network_interface_security_group_association" "primary" {
  for_each = local.nodes_by_id

  network_interface_id      = azurerm_network_interface.primary[each.key].id
  network_security_group_id = var.nsg_ids[each.value.component_type]
}

resource "azurerm_network_interface" "extra" {
  for_each = local.extra_ifaces

  name                = "${var.deployment_name}-${each.value.node_id}-nic${each.value.iface.pos}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = try(var.node_tags[each.value.node_id], {})

  ip_configuration {
    name                          = "ipconfig${each.value.iface.pos}"
    subnet_id                     = var.subnet_ids[each.value.iface.network]
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.iface.static_ip
    primary                       = true
  }

  dynamic "ip_configuration" {
    for_each = { for s in try(each.value.iface.secondary_ips, []) : s.purpose => s }
    content {
      name                          = "ipconfig-${each.value.iface.pos}-${ip_configuration.key}"
      subnet_id                     = var.subnet_ids[each.value.iface.network]
      private_ip_address_allocation = "Static"
      private_ip_address            = ip_configuration.value.ip
      primary                       = false
    }
  }
}

resource "azurerm_network_interface_security_group_association" "extra" {
  for_each = local.extra_ifaces

  network_interface_id      = azurerm_network_interface.extra[each.key].id
  network_security_group_id = var.nsg_ids[local.nodes_by_id[each.value.node_id].component_type]
}

resource "azurerm_linux_virtual_machine" "node" {
  for_each = local.nodes_by_id

  name                = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  location            = var.location
  resource_group_name = var.resource_group_name
  size                = local.vm_size[each.key]
  zone                = var.zone != null && var.zone != "" ? var.zone : null

  # Azure API requires an admin identity; this is NOT the Versa bootstrap user.
  admin_username                  = "azureuser"
  admin_password                  = random_password.azure_platform[each.key].result
  disable_password_authentication = false

  network_interface_ids = concat(
    [azurerm_network_interface.primary[each.key].id],
    [
      for iface in each.value.interfaces :
      azurerm_network_interface.extra["${each.key}|${iface.pos}"].id
      if iface.pos > 0
    ]
  )

  source_image_id = each.value.image_ref.identifier

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
    disk_size_gb         = local.root_gb[each.key]
  }

  tags = merge(try(var.node_tags[each.key], {}), {
    Name = lookup(var.hostnames, each.key, "${var.deployment_name}-${each.key}")
  })

  # prevent_destroy is a literal (OpenTofu/TF limitation). See docs/lifecycle.md.
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [admin_password]
  }
}

locals {
  provisioned_nodes = [
    for id, n in local.nodes_by_id : {
      id          = id
      instance_id = azurerm_linux_virtual_machine.node[id].id
      hostname    = lookup(var.hostnames, id, "${var.deployment_name}-${id}")
      mgmt_address = [
        for i in n.interfaces : i.static_ip if i.role == "MGMT"
      ][0]
      placement = merge(
        { region = var.location },
        var.zone != null && var.zone != "" ? { zone = var.zone } : {}
      )
      interfaces = [
        for iface in n.interfaces : merge(
          {
            name       = iface.name
            role       = iface.role
            private_ip = iface.static_ip
            network_id = var.subnet_ids[iface.network]
          },
          {
            public_ip = (
              iface.pos == 0 && contains(keys(var.public_ips), id)
              ? var.public_ips[id]
              : null
            )
            secondary_ips = try(iface.secondary_ips, [])
          }
        )
      ]
      security_control_ids = [var.nsg_ids[n.component_type]]
    }
  ]
}

output "provisioned_nodes" {
  value = local.provisioned_nodes
}
