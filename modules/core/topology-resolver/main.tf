variable "profile" { type = any }
variable "sizing" { type = any }
variable "deployment_name" { type = string }
variable "environment_type" { type = string }
variable "admin_boundary_ref" { type = string }
variable "release_family" { type = string }
variable "fips_mode" { type = bool }
variable "site_mapping" { type = map(any) }
variable "networks" {
  type = map(object({
    ownership    = string
    cidr         = optional(string)
    existing_ref = optional(string)
    public       = optional(bool)
    gateway      = optional(string)
  }))
}
variable "images" { type = map(any) }
variable "public_exposure" { type = any }
variable "ansible_runner_cidrs" { type = list(string) }
variable "tags" { type = map(string) }

locals {
  # DR-7 / requirements §12 interface layouts by app_role
  interface_layouts = {
    director = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "eth1", vos_index = null, role = "CTRL" },
    ]
    analytics = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "eth1", vos_index = null, role = "CTRL" },
    ]
    controller = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "vni-0/0", vos_index = "0/0", role = "CTRL" },
      { pos = 2, name = "vni-0/1", vos_index = "0/1", role = "WAN1" },
    ]
    hub_controller_three_if = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "vni-0/0", vos_index = "0/0", role = "WAN1" },
      { pos = 2, name = "vni-0/1", vos_index = "0/1", role = "LAN1" },
    ]
    hub_controller_four_if = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "vni-0/0", vos_index = "0/0", role = "WAN1" },
      { pos = 2, name = "vni-0/1", vos_index = "0/1", role = "WAN2" },
      { pos = 3, name = "vni-0/2", vos_index = "0/2", role = "LAN1" },
    ]
    service_vnf = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "vni-0/0", vos_index = "0/0", role = "CTRL" },
      { pos = 2, name = "vni-0/1", vos_index = "0/1", role = "WAN1" },
    ]
    # docs/03-interface-layout.md SASE Gateway: pos 2 is unused; LAN is pos 3.
    sase_gateway = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "vni-0/0", vos_index = "0/0", role = "WAN1" },
      { pos = 3, name = "vni-0/1", vos_index = "0/1", role = "LAN1" },
    ]
    concerto = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "eth1", vos_index = null, role = "CTRL" },
    ]
    # docs/03-interface-layout.md — VMS: eth0 MGMT (northbound), eth1 CTRL (southbound).
    vms = [
      { pos = 0, name = "eth0", vos_index = null, role = "MGMT" },
      { pos = 1, name = "eth1", vos_index = null, role = "CTRL" },
    ]
  }

  # Node-id rank words. Index 1..5 maps to the same words when the profile
  # does not set an explicit cluster role (controllers, service VNFs).
  role_abbrev = {
    primary    = "pri"
    secondary  = "sec"
    tertiary   = "ter"
    quaternary = "quad"
    quinary    = "quin"
    arbiter    = "arb"
  }
  ordinal_level = {
    1 = "pri"
    2 = "sec"
    3 = "ter"
    4 = "quad"
    5 = "quin"
  }
  # Address order within one component. Arbiter is after every numbered rank.
  address_rank = {
    pri  = 1
    sec  = 2
    ter  = 3
    quad = 4
    quin = 5
    arb  = 9
  }

  # Arbiters, Service VNF, and SASE Gateway reuse a sibling image and sizing row.
  image_fallback = {
    director_arbiter = "director"
    concerto_arbiter = "concerto"
    hub_controller   = "controller"
    service_vnf      = "controller"
    sase_gateway     = "controller"
  }
  sizing_component = {
    director_arbiter = "director"
    concerto_arbiter = "concerto"
    sase_gateway     = "hub_controller"
  }

  dependency_order = {
    director         = 10
    director_arbiter = 10
    concerto         = 20
    concerto_arbiter = 20
    analytics        = 30
    vms              = 40
    service_vnf      = 50
    controller       = 60
    hub_controller   = 60
    sase_gateway     = 70
  }

  site_fd = {
    for s in var.profile.sites : s.logical => s.failure_domain
  }

  # Expand components into node stubs
  node_stubs = flatten([
    for c in var.profile.components : [
      for i in range(c.count) : {
        component_type  = c.component_type
        app_role        = try(c.app_role, c.component_type)
        site            = c.site
        failure_domain  = local.site_fd[c.site]
        cluster_id      = try(c.cluster_id, "${c.component_type}-cluster")
        cluster_role    = try(c.cluster_role, "standalone")
        personality     = try(c.analytics_personality, null)
        vms_personality = try(c.vms_personality, null)
        arbiter         = contains(["director_arbiter", "concerto_arbiter"], c.component_type) || try(c.cluster_role, "") == "arbiter"
        sizing_ref      = try(c.sizing_ref, "250-cpe")
        hub_layout      = try(c.hub_interface_layout, "three_if")
        index           = i + 1
        # Explicit ranks keep their role (dir-pri-1, dir-arb-1).
        # Repeated members take a rank from position (ctrl-sec-1, svnf-sec-1).
        # VMS peers that share a personality stay pri and increment (vms-worker-pri-1, vms-worker-pri-2).
        level = (
          contains(keys(local.role_abbrev), try(c.cluster_role, "")) ? local.role_abbrev[c.cluster_role] :
          c.component_type == "vms" ? "pri" :
          lookup(local.ordinal_level, i + 1, tostring(i + 1))
        )
        name_index = (
          contains(keys(local.role_abbrev), try(c.cluster_role, "")) || c.component_type == "vms"
          ? i + 1
          : 1
        )
        # One reservation per component entry, on its first node.
        reserved_addresses = i == 0 ? try(c.reserved_addresses, []) : []
        short = (
          c.component_type == "director" || c.component_type == "director_arbiter" ? "dir" :
          c.component_type == "analytics" ? "ana" :
          c.component_type == "controller" ? "ctrl" :
          c.component_type == "hub_controller" ? "hub" :
          c.component_type == "concerto" || c.component_type == "concerto_arbiter" ? "conc" :
          c.component_type == "service_vnf" ? "svnf" :
          c.component_type == "sase_gateway" ? "sase" :
          c.component_type == "vms" ? "vms" : c.component_type
        )
      }
    ]
  ])

  # Ids use the short rank (pri/sec/ter/quad/quin/arb), never the site name.
  # Analytics and VMS personalities stay in the id so peers do not collide.
  nodes_keyed = {
    for n in local.node_stubs :
    (
      n.component_type == "sase_gateway"
      ? "${n.short}-${n.index}"
      : n.component_type == "analytics" && n.personality != null && n.personality != "standalone"
      ? "${n.short}-${n.personality}-${n.level}-${n.name_index}"
      : n.component_type == "vms" && n.vms_personality != null
      ? "${n.short}-${n.vms_personality}-${n.level}-${n.name_index}"
      : "${n.short}-${n.level}-${n.name_index}"
    ) => n
  }

  https_public = {
    director = try(var.public_exposure.director_https_public, false)
    concerto = try(var.public_exposure.concerto_https_public, false)
  }

  # Resolve interface layout key per node
  layout_for = {
    for id, n in local.nodes_keyed :
    id => (
      n.component_type == "hub_controller"
      ? (n.hub_layout == "four_if" ? "hub_controller_four_if" : "hub_controller_three_if")
      : (
        n.component_type == "director_arbiter" ? "director" :
        n.component_type == "concerto_arbiter" ? "concerto" :
        n.component_type
      )
    )
  }

  # Networks from profile + input ownership
  networks_resolved = [
    for pn in var.profile.networks : {
      role         = pn.role
      site         = pn.site
      key          = "${pn.role}@${pn.site}"
      ownership    = try(var.networks["${pn.role}@${pn.site}"].ownership, "create")
      cidr         = try(var.networks["${pn.role}@${pn.site}"].cidr, null)
      existing_ref = try(var.networks["${pn.role}@${pn.site}"].existing_ref, null)
      # Input public wins when set. An omitted flag falls through to the profile.
      # coalesce drops null; a bare try() would keep null and skip the profile.
      public = coalesce(
        try(var.networks["${pn.role}@${pn.site}"].public, null),
        try(pn.public, null),
        false,
      )
      gateway = try(var.networks["${pn.role}@${pn.site}"].cidr, null) != null ? cidrhost(var.networks["${pn.role}@${pn.site}"].cidr, 1) : null
    }
  ]

  network_by_key = {
    for n in local.networks_resolved : n.key => n
  }

  # Build interfaces without IPs first
  nodes_with_ifaces = {
    for id, n in local.nodes_keyed : id => merge(n, {
      id               = id
      dependency_order = lookup(local.dependency_order, n.component_type, 100)
      sizing = {
        cpu       = var.sizing[n.sizing_ref].components[lookup(local.sizing_component, n.component_type, n.component_type)].cpu
        memory_gb = var.sizing[n.sizing_ref].components[lookup(local.sizing_component, n.component_type, n.component_type)].memory_gb
        storage   = var.sizing[n.sizing_ref].components[lookup(local.sizing_component, n.component_type, n.component_type)].storage
      }
      aws_instance_type = try(
        var.sizing[n.sizing_ref].components[lookup(local.sizing_component, n.component_type, n.component_type)].aws_instance_type,
        null
      )
      image_key = (
        contains(keys(var.images), n.component_type) ? n.component_type :
        contains(keys(local.image_fallback), n.component_type) && contains(keys(var.images), local.image_fallback[n.component_type]) ? local.image_fallback[n.component_type] :
        n.component_type
      )
      interfaces_base = [
        for iface in local.interface_layouts[local.layout_for[id]] : {
          pos       = iface.pos
          name      = iface.name
          vos_index = iface.vos_index
          role      = iface.role
          network   = "${iface.role}@${n.site}"
          public = (
            iface.role == "MGMT" && contains(["director", "director_arbiter"], n.component_type) ? local.https_public.director :
            iface.role == "MGMT" && contains(["concerto", "concerto_arbiter"], n.component_type) ? local.https_public.concerto :
            iface.role == "WAN1" && n.component_type != "service_vnf"
          )
          publish_mechanism = (
            (iface.role == "MGMT" && contains(["director", "director_arbiter"], n.component_type) && local.https_public.director) ||
            (iface.role == "MGMT" && contains(["concerto", "concerto_arbiter"], n.component_type) && local.https_public.concerto) ||
            (iface.role == "WAN1" && n.component_type != "service_vnf")
          ) ? "direct_ip" : null
        }
      ]
    })
  }

  # Assign static IPs per subnet. Order is component, then rank
  # (pri, sec, ter, quad, quin, arb), then id. Host numbers start at .11.
  iface_flat = flatten([
    for id, n in local.nodes_with_ifaces : [
      for iface in n.interfaces_base : merge(iface, {
        node_id          = id
        dependency_order = n.dependency_order
        sort_key         = "${format("%05d", n.dependency_order)}|${format("%02d", lookup(local.address_rank, n.level, 0))}|${id}|${format("%02d", iface.pos)}"
      })
    ]
  ])

  iface_by_sort_key = {
    for i in local.iface_flat : i.sort_key => i
  }

  ifaces_by_network = {
    for net_key in distinct([for i in local.iface_flat : i.network]) :
    net_key => [
      for sk in sort([for i in local.iface_flat : i.sort_key if i.network == net_key]) :
      local.iface_by_sort_key[sk]
    ]
  }

  # Map (node_id, pos) -> static_ip
  assigned_ips = merge([
    for net_key, ifaces in local.ifaces_by_network : {
      for idx, iface in ifaces :
      "${iface.node_id}|${iface.pos}" => (
        try(local.network_by_key[net_key].cidr, null) != null
        ? cidrhost(local.network_by_key[net_key].cidr, 11 + idx)
        : null
      )
    }
  ]...)

  nodes_raw = [
    for id, n in local.nodes_with_ifaces : merge(
      {
        id                = id
        component_type    = n.component_type
        app_role          = n.app_role
        arbiter           = n.arbiter
        cluster           = { id = n.cluster_id, role = n.cluster_role }
        site              = n.site
        failure_domain    = n.failure_domain
        sizing            = n.sizing
        aws_instance_type = n.aws_instance_type
        image_ref = merge(
          {
            component_type = n.component_type
            release_family = var.release_family
            identifier     = var.images[n.image_key].identifier
            format         = var.images[n.image_key].format
            version        = var.images[n.image_key].version
            fips           = try(var.images[n.image_key].fips, false)
          },
          try(var.images[n.image_key].build, null) != null ? { build = var.images[n.image_key].build } : {},
          try(var.images[n.image_key].checksum, null) != null ? { checksum = var.images[n.image_key].checksum } : {},
          try(var.images[n.image_key].provenance, null) != null ? { provenance = var.images[n.image_key].provenance } : {},
          try(var.images[n.image_key].provider_location, null) != null ? { provider_location = var.images[n.image_key].provider_location } : {}
        )
        interfaces = [
          for iface in n.interfaces_base : merge(
            {
              pos          = iface.pos
              name         = iface.name
              vos_index    = iface.vos_index
              role         = iface.role
              network      = iface.network
              address_mode = "static"
              static_ip    = local.assigned_ips["${id}|${iface.pos}"]
              public       = iface.public
              secondary_ips = [
                for r in try(n.reserved_addresses, []) : {
                  ip      = cidrhost(local.network_by_key["${r.role}@${n.site}"].cidr, r.host_index)
                  purpose = r.purpose
                }
                if r.role == iface.role && try(local.network_by_key["${r.role}@${n.site}"].cidr, null) != null
              ]
            },
            iface.publish_mechanism != null ? { publish_mechanism = iface.publish_mechanism } : {}
          )
        ]
        dependency_order = n.dependency_order
      },
      n.personality != null ? { personality = n.personality } : {},
      n.vms_personality != null ? { vms_personality = n.vms_personality } : {}
    )
  ]

  instance_type_hints = {
    for id, n in local.nodes_with_ifaces : id => n.aws_instance_type
    if n.aws_instance_type != null
  }

  sites = [
    for s in var.profile.sites : {
      logical        = s.logical
      failure_domain = s.failure_domain
      physical       = var.site_mapping[s.logical]
    }
  ]

  # Jump host is the primary Director. Lab's single node is role standalone.
  primary_director = [
    for n in local.nodes_raw : n.id
    if n.component_type == "director" && contains(["primary", "standalone"], try(n.cluster.role, ""))
  ][0]

  public_endpoints_flat = flatten([
    for n in local.nodes_raw : [
      for iface in n.interfaces : {
        node      = n.id
        interface = iface.name
        port      = 443
        mechanism = "direct_ip"
      } if try(iface.publish_mechanism, null) == "direct_ip" && iface.role == "MGMT" && iface.public
    ]
  ])

  # Minimal security flows for lab (from requirements §13)
  security_flows = [
    {
      src_component = "internet"
      src_net       = "any"
      dst_component = "director"
      dst_net       = "MGMT"
      proto         = "tcp"
      ports         = "443"
      direction     = "inbound"
      purpose       = "GUI/REST"
      public        = true
      required      = true
    },
    {
      src_component = "internet"
      src_net       = "any"
      dst_component = "analytics"
      dst_net       = "MGMT"
      proto         = "tcp"
      ports         = "443"
      direction     = "inbound"
      purpose       = "REST"
      public        = true
      required      = true
    },
    {
      src_component = "internet"
      src_net       = "any"
      dst_component = "concerto"
      dst_net       = "MGMT"
      proto         = "tcp"
      ports         = "443"
      direction     = "inbound"
      purpose       = "portal"
      public        = true
      required      = true
    },
    {
      src_component = "ansible_runner"
      src_net       = "runner"
      dst_component = "director"
      dst_net       = "MGMT"
      proto         = "tcp"
      ports         = "22"
      direction     = "inbound"
      purpose       = "Ansible SSH"
      public        = false
      required      = true
    },
    {
      src_component = "director"
      src_net       = "CTRL"
      dst_component = "controller"
      dst_net       = "CTRL"
      proto         = "tcp"
      ports         = "2022,8443"
      direction     = "inbound"
      purpose       = "NETCONF/REST"
      public        = false
      required      = true
    },
    {
      src_component = "director"
      src_net       = "CTRL"
      dst_component = "analytics"
      dst_net       = "CTRL"
      proto         = "tcp"
      ports         = "9182,9183"
      direction     = "bidirectional"
      purpose       = "Director-Analytics mesh"
      public        = false
      required      = true
    },
    {
      src_component = "branch"
      src_net       = "WAN"
      dst_component = "controller"
      dst_net       = "WAN1"
      proto         = "udp"
      ports         = "4790,500,4500"
      direction     = "inbound"
      purpose       = "SD-WAN transport"
      public        = true
      required      = true
    },
    {
      src_component = "branch"
      src_net       = "WAN"
      dst_component = "sase_gateway"
      dst_net       = "WAN1"
      proto         = "udp"
      ports         = "4790,500,4500"
      direction     = "inbound"
      purpose       = "SD-WAN transport"
      public        = true
      required      = true
    },
  ]

  capacity_requirements = concat(
    [
      for n in local.networks_resolved : {
        network            = n.key
        min_free_addresses = length([for node in local.nodes_raw : node if anytrue([for i in node.interfaces : i.network == n.key])])
        min_prefix         = 28
      }
    ],
    [
      {
        public_ip_count         = length(local.public_endpoints_flat)
        security_group_count    = length(distinct([for n in local.nodes_raw : n.component_type]))
        max_interfaces_any_node = max([for n in local.nodes_raw : length(n.interfaces)]...)
      }
    ]
  )

  # BR-04 interface layout check (Controller / Hub / Service VNF)
  br04_violations = flatten([
    for n in local.nodes_raw : [
      for expected in(
        n.app_role == "controller" || n.component_type == "controller" ? local.interface_layouts.controller :
        n.component_type == "service_vnf" ? local.interface_layouts.service_vnf :
        n.component_type == "sase_gateway" ? local.interface_layouts.sase_gateway :
        n.component_type == "hub_controller" ? (
          length(n.interfaces) == 4 ? local.interface_layouts.hub_controller_four_if : local.interface_layouts.hub_controller_three_if
        ) : []
      ) : "pos ${expected.pos} on ${n.id}"
      if length([for i in n.interfaces : i if i.pos == expected.pos && i.role == expected.role && i.name == expected.name]) != 1
    ]
  ])

  br04_hub_vni2_violations = [
    for n in local.nodes_raw : "hub vni-0/2 present while vni-0/1 is LAN on ${n.id}"
    if n.component_type == "hub_controller" && length([
      for i in n.interfaces : i.name if i.name == "vni-0/2"
      ]) > 0 && length([
      for i in n.interfaces : i if i.name == "vni-0/1" && contains(["LAN1", "LAN2"], i.role)
    ]) > 0
  ]

  br04_service_vnf_lan_violations = [
    for n in local.nodes_raw : "service_vnf LAN role on ${n.id}"
    if n.component_type == "service_vnf" && length([
      for i in n.interfaces : i if contains(["LAN1", "LAN2"], i.role)
    ]) > 0
  ]

  br04_all_violations = concat(
    local.br04_violations,
    local.br04_hub_vni2_violations,
    local.br04_service_vnf_lan_violations,
  )

  # BR-08 duplicate IPs
  all_ips = [
    for n in local.nodes_raw : [
      for i in n.interfaces : i.static_ip if i.static_ip != null
    ]
  ]
  all_ips_flat = flatten(local.all_ips)
  duplicate_ips = [
    for ip in distinct(local.all_ips_flat) : ip
    if length([for x in local.all_ips_flat : x if x == ip]) > 1
  ]

  networks_out = [
    for n in local.networks_resolved : merge(
      {
        role      = n.role
        site      = n.site
        ownership = n.ownership
        public    = n.public
      },
      n.cidr != null ? { cidr = n.cidr } : {},
      n.existing_ref != null ? { existing_ref = n.existing_ref } : {},
      n.gateway != null ? { gateway = n.gateway } : {}
    )
  ]

  # Schema-clean nodes for resolved (drop provider-only aws_instance_type)
  nodes_for_resolved = [
    for n in local.nodes_raw : {
      for k, v in n : k => v if k != "aws_instance_type"
    }
  ]

  resolved_without_hostnames = {
    schema_version = "1.0"
    deployment = merge(
      {
        name               = var.deployment_name
        environment_type   = var.environment_type
        admin_boundary_ref = var.admin_boundary_ref
        profile = {
          name    = var.profile.name
          version = var.profile.version
          custom  = try(var.profile.custom, false)
        }
        release_family = var.release_family
        fips_mode      = var.fips_mode
      },
      length(var.tags) > 0 ? { tags = var.tags } : {}
    )
    sites            = local.sites
    networks         = local.networks_out
    nodes            = local.nodes_for_resolved
    security_flows   = local.security_flows
    public_endpoints = local.public_endpoints_flat
    admin_access = merge(
      {
        ssh_public_enabled   = try(var.public_exposure.ssh.public_enabled, false)
        ansible_runner_cidrs = var.ansible_runner_cidrs
        primary_director     = local.primary_director
        ssh_username         = "admin"
      },
      length(try(var.public_exposure.ssh.admin_cidrs, [])) > 0 ? { admin_cidrs = var.public_exposure.ssh.admin_cidrs } : {}
    )
    capacity_requirements = local.capacity_requirements
  }
}

resource "terraform_data" "topology_guards" {
  input = {
    br04 = length(local.br04_all_violations)
    br08 = length(local.duplicate_ips)
  }

  lifecycle {
    precondition {
      condition     = length(local.br04_all_violations) == 0
      error_message = "BR-04: Interface layout/order mismatch: ${join(", ", local.br04_all_violations)}."
    }
    precondition {
      condition     = length(local.duplicate_ips) == 0
      error_message = "BR-08: Duplicate static IPs: ${join(", ", local.duplicate_ips)}."
    }
    precondition {
      condition = alltrue([
        for n in local.networks_resolved :
        n.ownership != "create" || try(n.cidr, null) != null
      ])
      error_message = "BR-08: Create networks require valid CIDRs."
    }
  }
}

output "nodes_raw" {
  value = local.nodes_raw
}

output "resolved_without_hostnames" {
  value = local.resolved_without_hostnames
}

output "instance_type_hints" {
  value = local.instance_type_hints
}
