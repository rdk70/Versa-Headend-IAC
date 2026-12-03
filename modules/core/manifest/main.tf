# Assemble manifest.json, Ansible inventory, and human report from resolved + provisioned.

variable "resolved" {
  type = any
}

variable "provisioned" {
  type = any
}

variable "hostnames" {
  type    = map(string)
  default = {}
}

variable "advisories" {
  type    = list(string)
  default = []
}

variable "output_dir" {
  type        = string
  description = "Directory for manifest.json, inventory.ini, report.md"
}

variable "phase" {
  type        = string
  default     = "post-apply"
  description = "plan-preview or post-apply"
}

locals {
  generated_at = timestamp()

  prov_nodes = { for n in var.provisioned.nodes : n.id => n }
  prov_ifaces = {
    for id, n in local.prov_nodes : id => {
      for i in n.interfaces : i.name => i
    }
  }

  primary_director = var.resolved.admin_access.primary_director
  primary_mgmt = coalesce(
    try(local.prov_nodes[local.primary_director].mgmt_address, null),
    [
      for n in var.resolved.nodes : [
        for i in n.interfaces : i.static_ip if i.role == "MGMT"
      ][0] if n.id == local.primary_director
    ][0]
  )

  ansible_groups_for = {
    for n in var.resolved.nodes : n.id => compact([
      (
        n.component_type == "director" || n.component_type == "director_arbiter" ? "directors" :
        n.component_type == "analytics" ? "analytics" :
        n.component_type == "controller" ? "controllers" :
        n.component_type == "hub_controller" ? "hub_controllers" :
        n.component_type == "concerto" || n.component_type == "concerto_arbiter" ? "concerto" :
        n.component_type == "vms" ? "vms" :
        n.component_type == "service_vnf" ? "service_vnfs" :
        n.component_type == "sase_gateway" ? "sase_gateways" : n.component_type
      ),
      try(n.vms_personality, null) != null ? "vms_${n.vms_personality}" : null,
      try(n.cluster.role, null) != null ? (
        (n.component_type == "director" || n.component_type == "director_arbiter") && n.cluster.role == "primary" ? "directors_primary" :
        (n.component_type == "director" || n.component_type == "director_arbiter") && n.cluster.role == "standalone" ? "directors_primary" :
        n.component_type == "analytics" && try(n.personality, "") == "search" ? "analytics_search" :
        n.component_type == "analytics" && try(n.personality, "") == "standalone" ? "analytics_standalone" :
        null
      ) : null,
      "site_${n.site}",
    ])
  }

  reachable_via_director = [
    for n in var.resolved.nodes : n.id
    if !contains(["director", "director_arbiter"], n.component_type)
  ]

  manifest = {
    schema_version = "1.2"
    deployment = {
      name               = var.resolved.deployment.name
      environment_type   = var.resolved.deployment.environment_type
      admin_boundary_ref = var.resolved.deployment.admin_boundary_ref
      profile            = var.resolved.deployment.profile
      release_family     = var.resolved.deployment.release_family
      fips_mode          = var.resolved.deployment.fips_mode
      generated_at       = local.generated_at
    }
    ansible_access = {
      path                                           = "runner -> primary_director -> other_components"
      primary_director                               = local.primary_director
      primary_director_mgmt_address                  = local.primary_mgmt
      ssh_username                                   = "admin"
      runner_source_cidrs                            = var.resolved.admin_access.ansible_runner_cidrs
      components_reachable_only_via_primary_director = local.reachable_via_director
      bastion_or_proxy                               = null
    }
    nodes = [
      for n in var.resolved.nodes : {
        id                    = n.id
        component_type        = n.component_type
        component_role        = n.app_role
        analytics_personality = try(n.personality, null)
        vms_personality       = try(n.vms_personality, null)
        arbiter               = try(n.arbiter, false)
        cluster               = n.cluster
        dependency_order      = n.dependency_order
        hostname              = try(local.prov_nodes[n.id].hostname, lookup(var.hostnames, n.id, n.id))
        instance_id           = try(local.prov_nodes[n.id].instance_id, "pending")
        site                  = n.site
        failure_domain        = n.failure_domain
        physical = try(local.prov_nodes[n.id].placement, [
          for s in var.resolved.sites : s.physical if s.logical == n.site
        ][0])
        mgmt_address = coalesce(
          try(local.prov_nodes[n.id].mgmt_address, null),
          [for i in n.interfaces : i.static_ip if i.role == "MGMT"][0]
        )
        interfaces = [
          for i in n.interfaces : {
            pos           = i.pos
            name          = i.name
            role          = i.role
            private_ip    = coalesce(try(local.prov_ifaces[n.id][i.name].private_ip, null), i.static_ip)
            public_ip     = try(local.prov_ifaces[n.id][i.name].public_ip, null)
            mac_address   = try(local.prov_ifaces[n.id][i.name].mac_address, null)
            nat           = try(local.prov_ifaces[n.id][i.name].nat, null)
            network_id    = try(local.prov_ifaces[n.id][i.name].network_id, "pending")
            secondary_ips = try(local.prov_ifaces[n.id][i.name].secondary_ips, try(i.secondary_ips, []))
          }
        ]
        public_addresses = compact([
          for i in try(local.prov_nodes[n.id].interfaces, []) : i.public_ip
          if try(i.public_ip, null) != null
        ])
        image = n.image_ref
        resource_profile = {
          cpu        = n.sizing.cpu
          memory_gb  = n.sizing.memory_gb
          storage_gb = try(sum([for s in n.sizing.storage : s.gb]), 0)
        }
        security_control_ids = try(local.prov_nodes[n.id].security_control_ids, [])
        ownership_mode       = "create"
        ansible_groups       = local.ansible_groups_for[n.id]
        ansible_host_vars = {
          versa_role   = n.app_role
          cluster_role = n.cluster.role
          # Planned static MGMT IP (resolved); ansible_host may be DHCP until Ansible applies this.
          versa_planned_mgmt_ip = [for i in n.interfaces : i.static_ip if i.role == "MGMT"][0]
        }
      }
    ]
    networks = [
      for net in var.resolved.networks : {
        role          = net.role
        site          = net.site
        ownership     = net.ownership
        public        = net.public
        cidr          = try(net.cidr, null)
        prefix_length = try(net.cidr, null) != null ? tonumber(split("/", net.cidr)[1]) : null
        gateway       = try(net.gateway, null)
      }
    ]
    connectivity           = try(var.provisioned.connectivity, [])
    public_endpoints       = try(var.provisioned.public_endpoints, [])
    custom_profile_warning = try(var.resolved.deployment.profile.custom, false) ? "Custom profile — not a Versa-validated design." : null
  }

  # Ansible INI inventory
  all_hosts = [
    for n in local.manifest.nodes :
    "${n.id} ansible_host=${coalesce(n.mgmt_address, n.ansible_host_vars.versa_planned_mgmt_ip)} ansible_user=admin versa_role=${n.component_role} cluster_role=${n.cluster.role} versa_planned_mgmt_ip=${n.ansible_host_vars.versa_planned_mgmt_ip}"
  ]

  group_members = {
    for g in distinct(flatten([for n in local.manifest.nodes : n.ansible_groups])) :
    g => [for n in local.manifest.nodes : n.id if contains(n.ansible_groups, g)]
  }

  inventory_ini = join("\n", concat(
    ["[all]"],
    local.all_hosts,
    [""],
    flatten([
      for g, members in local.group_members : concat(
        ["[${g}]"],
        members,
        [""]
      )
    ])
  ))

  report = templatefile("${path.module}/report.md.tftpl", {
    deployment             = var.resolved.deployment
    generated_at           = local.generated_at
    phase                  = var.phase
    custom_profile_warning = local.manifest.custom_profile_warning
    sites                  = var.resolved.sites
    nodes                  = var.resolved.nodes
    networks               = var.resolved.networks
    public_endpoints       = local.manifest.public_endpoints
    security_flows         = try(var.resolved.security_flows, [])
    connectivity           = try(var.provisioned.connectivity, [])
    admin_access           = var.resolved.admin_access
    ansible_access         = local.manifest.ansible_access
    advisories             = var.advisories
    component_summary = [
      for n in var.resolved.nodes : {
        component_type        = n.component_type
        app_role              = n.app_role
        analytics_personality = coalesce(try(n.vms_personality, null), try(n.personality, null), "-")
        count                 = 1
        site                  = n.site
        cluster_id            = n.cluster.id
        cluster_role          = n.cluster.role
      }
    ]
    anti_affinity_status = "n/a (single-site lab)"
    managed_resources = [
      for n in local.manifest.nodes : {
        name            = n.id
        ownership_mode  = n.ownership_mode
        prevent_destroy = true
      }
    ]
  })
}

resource "local_file" "manifest" {
  content  = jsonencode(local.manifest)
  filename = "${var.output_dir}/manifest.json"
}

resource "local_file" "manifest_yaml" {
  content  = yamlencode(local.manifest)
  filename = "${var.output_dir}/manifest.yaml"
}

resource "local_file" "inventory" {
  content  = local.inventory_ini
  filename = "${var.output_dir}/inventory.ini"
}

resource "local_file" "report" {
  content  = local.report
  filename = "${var.output_dir}/report.md"
}

output "manifest" {
  value = local.manifest
}

output "manifest_path" {
  value = local_file.manifest.filename
}

output "manifest_yaml_path" {
  value = local_file.manifest_yaml.filename
}

output "inventory_path" {
  value = local_file.inventory.filename
}

output "report_path" {
  value = local_file.report.filename
}
