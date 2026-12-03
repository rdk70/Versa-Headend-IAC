variable "profile" { type = any }
variable "sizing" { type = any }
variable "capabilities" { type = any }
variable "environment_type" { type = string }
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

locals {
  # Expand component counts for rule checks
  expanded = flatten([
    for c in var.profile.components : [
      for i in range(c.count) : c
    ]
  ])

  directors = [
    for c in local.expanded : c
    if contains(["director", "director_arbiter"], c.component_type)
  ]
  director_members = [
    for c in local.directors : c
    if c.component_type == "director"
  ]
  director_arbiters = [
    for c in local.directors : c
    if c.component_type == "director_arbiter"
  ]

  concertos = [
    for c in local.expanded : c
    if contains(["concerto", "concerto_arbiter"], c.component_type)
  ]
  concerto_primary = [
    for c in local.concertos : c
    if try(c.cluster_role, "") == "primary"
  ]
  concerto_secondary = [
    for c in local.concertos : c
    if try(c.cluster_role, "") == "secondary"
  ]
  concerto_arbiters = [
    for c in local.concertos : c
    if c.component_type == "concerto_arbiter" || try(c.cluster_role, "") == "arbiter"
  ]

  analytics_nodes = [
    for c in local.expanded : c
    if c.component_type == "analytics"
  ]

  vms_nodes = [
    for c in local.expanded : c
    if c.component_type == "vms"
  ]

  # BR-03: analytics per site by personality
  analytics_by_site = {
    for site in distinct([for a in local.analytics_nodes : a.site]) :
    site => {
      analytics = length([
        for a in local.analytics_nodes : a
        if a.site == site && contains(["analytics", "standalone"], try(a.analytics_personality, "standalone"))
      ])
      # standalone counts as analytics personality for lab; search/log_forwarder separate
      search = length([
        for a in local.analytics_nodes : a
        if a.site == site && try(a.analytics_personality, "") == "search"
      ])
      log_forwarder = length([
        for a in local.analytics_nodes : a
        if a.site == site && try(a.analytics_personality, "") == "log_forwarder"
      ])
    }
  }

  analytics_sites = length(keys(local.analytics_by_site))

  required_sites = [
    for s in var.profile.sites : s.logical
    if s.required
  ]

  missing_sites = [
    for s in local.required_sites : s
    if !contains(keys(var.site_mapping), s)
  ]

  ssh_public  = try(var.public_exposure.ssh.public_enabled, false)
  admin_cidrs = try(var.public_exposure.ssh.admin_cidrs, [])

  # BR-05 FIPS naming (Director/Analytics/Concerto only)
  fips_checked_types = ["director", "director_arbiter", "analytics", "concerto", "concerto_arbiter"]
  fips_image_violations = [
    for t in local.fips_checked_types :
    t
    if contains(keys(var.images), t) && (
      (var.fips_mode && !can(regex("(?i)fips", try(var.images[t].identifier, ""))) && try(var.images[t].fips, false) != true)
      || (!var.fips_mode && (can(regex("(?i)fips", try(var.images[t].identifier, ""))) || try(var.images[t].fips, false) == true))
    )
  ]

  # BR-01 — release family is 23.1 only (≤4 Director members + ≤1 arbiter).
  br01_ok = (
    var.release_family == "23.1"
    && length(local.director_members) <= 4
    && length(local.director_arbiters) <= 1
  )

  # BR-02
  br02_ok = (
    length(local.concertos) <= 9
    && length(local.concerto_primary) <= 4
    && length(local.concerto_secondary) <= 4
    && length(local.concerto_arbiters) <= 1
  )

  # BR-03
  br03_per_site_ok = alltrue([
    for site, counts in local.analytics_by_site :
    counts.analytics <= 4 && counts.search <= 2 && counts.log_forwarder <= 8
  ])
  br03_sites_ok = local.analytics_sites <= 2

  # BR-12 VMS
  vms_count = length(local.vms_nodes)
  br12_ok   = local.vms_count == 0 || local.vms_count == 1 || local.vms_count >= 3

  # BR-09
  br09_ok = !local.ssh_public || (
    length(local.admin_cidrs) > 0 && !contains(local.admin_cidrs, "0.0.0.0/0")
  )

  # BR-10 image format vs capabilities
  image_formats_ok = alltrue([
    for k, img in var.images :
    contains(var.capabilities.image_formats, img.format)
  ])

  # Provider restriction on profile
  provider_ok = (
    length(try(var.profile.provider_restrictions, [])) == 0
    || contains(var.profile.provider_restrictions, var.environment_type)
  )

  # Release applicability
  release_ok = contains(var.profile.release_applicability, var.release_family)

  # Profile version match when catalog profile
  version_ok = try(var.profile.version, null) == null || true

  # Create-network requires can_create
  create_nets = [
    for k, n in var.networks : k
    if try(n.ownership, "") == "create"
  ]
  create_ok = length(local.create_nets) == 0 || var.capabilities.network.can_create

  # Missing images for declared components
  image_fallback = {
    director_arbiter = "director"
    concerto_arbiter = "concerto"
    hub_controller   = "controller"
    service_vnf      = "controller"
    sase_gateway     = "controller"
  }
  needed_image_types = distinct([for c in local.expanded : c.component_type])
  missing_images = [
    for t in local.needed_image_types : t
    if !contains(keys(var.images), t) && !contains(keys(var.images), lookup(local.image_fallback, t, t))
  ]

  # CIDR present for create
  create_without_cidr = [
    for k, n in var.networks : k
    if try(n.ownership, "") == "create" && try(n.cidr, null) == null
  ]

  use_existing_without_ref = [
    for k, n in var.networks : k
    if try(n.ownership, "") == "use_existing" && try(n.existing_ref, null) == null
  ]

  # Roles each component places on a subnet. Used only to know which .11+
  # addresses a reserved address must not reuse.
  reserved_role_layout = {
    director         = ["MGMT", "CTRL"]
    director_arbiter = ["MGMT", "CTRL"]
    concerto         = ["MGMT", "CTRL"]
    concerto_arbiter = ["MGMT", "CTRL"]
    analytics        = ["MGMT", "CTRL"]
    controller       = ["MGMT", "CTRL", "WAN1"]
    service_vnf      = ["MGMT", "CTRL", "WAN1"]
    sase_gateway     = ["MGMT", "WAN1", "LAN1"]
    vms              = ["MGMT", "CTRL"]
  }

  nic_role_keys = flatten([
    for c in local.expanded : [
      for role in(
        c.component_type == "hub_controller" && try(c.hub_interface_layout, "three_if") == "four_if"
        ? ["MGMT", "WAN1", "WAN2", "LAN1"]
        : c.component_type == "hub_controller"
        ? ["MGMT", "WAN1", "LAN1"]
        : lookup(local.reserved_role_layout, c.component_type, [])
      ) : "${role}@${c.site}"
    ]
  ])

  nic_counts = {
    for key in distinct(local.nic_role_keys) :
    key => length([for item in local.nic_role_keys : item if item == key])
  }

  # First node of a component entry carries that entry's reserved addresses.
  reserved_requests = flatten([
    for c in var.profile.components : [
      for r in try(c.reserved_addresses, []) : {
        label      = "${c.component_type} ${r.purpose} on ${r.role}@${c.site}"
        purpose    = r.purpose
        role       = r.role
        site       = c.site
        host_index = r.host_index
        net_key    = "${r.role}@${c.site}"
        cidr       = try(var.networks["${r.role}@${c.site}"].cidr, null)
      }
    ] if try(c.count, 0) > 0
  ])

  reserved_evaluated = [
    for r in local.reserved_requests : merge(r, (
      r.cidr == null ? { size = null, norm = null, ip = null } : {
        size                  = tonumber(format("%.0f", pow(2, 32 - tonumber(split("/", r.cidr)[1]))))
        norm = (
          r.host_index < 0
          ? tonumber(format("%.0f", pow(2, 32 - tonumber(split("/", r.cidr)[1])))) + r.host_index
          : r.host_index
        )
        ip = (
          (
            r.host_index < 0
            ? tonumber(format("%.0f", pow(2, 32 - tonumber(split("/", r.cidr)[1])))) + r.host_index
            : r.host_index
          ) >= 0
          && (
            r.host_index < 0
            ? tonumber(format("%.0f", pow(2, 32 - tonumber(split("/", r.cidr)[1])))) + r.host_index
            : r.host_index
          ) < tonumber(format("%.0f", pow(2, 32 - tonumber(split("/", r.cidr)[1]))))
        ) ? cidrhost(r.cidr, r.host_index) : null
      }
    ))
  ]

  reserved_address_errors = flatten([
    for r in local.reserved_evaluated : concat(
      r.cidr == null ? ["${r.label}: ${r.net_key} has no CIDR, so the reserved address cannot be placed"] : [],
      r.cidr != null && r.ip == null ? ["${r.label}: host_index ${r.host_index} is outside ${r.cidr}"] : [],
      r.ip != null && (r.norm < 4 || r.norm == r.size - 1) ? ["${r.label}: ${r.ip} is a cloud-reserved address in ${r.cidr} (first four or last)"] : [],
      r.ip != null && contains([
        for i in range(lookup(local.nic_counts, r.net_key, 0)) : cidrhost(r.cidr, 11 + i)
      ], r.ip) ? ["${r.label}: ${r.ip} collides with a node address in ${r.cidr}"] : [],
    )
  ])

  reserved_ip_list = [for r in local.reserved_evaluated : r.ip if r.ip != null]
  reserved_duplicate_errors = [
    for ip in distinct(local.reserved_ip_list) : "reserved address ${ip} is used more than once"
    if length([for x in local.reserved_ip_list : x if x == ip]) > 1
  ]

  advisories = compact(concat(
    [
      for k, img in var.images :
      try(img.checksum, null) == null ? "AR-04: image '${k}' missing checksum/metadata" : null
    ],
    try(var.profile.custom, false) ? ["AR-03: custom profile — not a Versa-validated design"] : [],
  ))
}

resource "terraform_data" "blocking_rules" {
  input = {
    br01     = local.br01_ok
    br02     = local.br02_ok
    br03     = local.br03_per_site_ok && local.br03_sites_ok
    br05     = length(local.fips_image_violations) == 0
    br06     = length(local.missing_sites) == 0
    br09     = local.br09_ok
    br10     = local.image_formats_ok && local.provider_ok
    br12     = local.br12_ok
    reserved = length(local.reserved_address_errors) == 0 && length(local.reserved_duplicate_errors) == 0
  }

  lifecycle {
    precondition {
      condition     = local.br01_ok
      error_message = "BR-01: release_family must be 23.1, with at most 4 Director members and 1 arbiter."
    }
    precondition {
      condition     = local.br02_ok
      error_message = "BR-02: Concerto cluster exceeds ≤9 (≤4 primary + ≤4 secondary + ≤1 arbiter)."
    }
    precondition {
      condition     = local.br03_per_site_ok && local.br03_sites_ok
      error_message = "BR-03: Analytics exceeds ≤4 analytics + ≤2 search + ≤8 log-forwarders per site, or >2 sites."
    }
    precondition {
      condition     = length(local.fips_image_violations) == 0
      error_message = "BR-05: FIPS naming mismatch for Director/Analytics/Concerto images: ${join(", ", local.fips_image_violations)}."
    }
    precondition {
      condition     = length(local.missing_sites) == 0
      error_message = "BR-06: Missing site_mapping for required logical sites: ${join(", ", local.missing_sites)}."
    }
    precondition {
      condition     = local.br09_ok
      error_message = "BR-09: Public SSH requires explicit admin_cidrs and forbids 0.0.0.0/0."
    }
    precondition {
      condition     = local.image_formats_ok
      error_message = "BR-10: One or more image formats are not supported by provider capabilities."
    }
    precondition {
      condition     = local.provider_ok
      error_message = "BR-10: Profile provider_restrictions exclude environment_type=${var.environment_type}."
    }
    precondition {
      condition     = local.release_ok
      error_message = "Profile release_applicability does not include release_family=${var.release_family}."
    }
    precondition {
      condition     = local.br12_ok
      error_message = "BR-12: VMS node count must be 1 (lab) or ≥3 (HA); got ${local.vms_count}."
    }
    precondition {
      condition     = local.create_ok
      error_message = "BR-10: Provider cannot create networks but create ownership was requested."
    }
    precondition {
      condition     = length(local.missing_images) == 0
      error_message = "Missing images for component types: ${join(", ", local.missing_images)}."
    }
    precondition {
      condition     = length(local.create_without_cidr) == 0
      error_message = "Create networks missing cidr: ${join(", ", local.create_without_cidr)}."
    }
    precondition {
      condition     = length(local.use_existing_without_ref) == 0
      error_message = "use_existing networks missing existing_ref: ${join(", ", local.use_existing_without_ref)}."
    }
    precondition {
      condition     = length(var.ansible_runner_cidrs) > 0
      error_message = "ansible_runner_cidrs must be non-empty (Ansible access path)."
    }
    precondition {
      condition     = length(local.reserved_address_errors) == 0 && length(local.reserved_duplicate_errors) == 0
      error_message = "Reserved address: ${join("; ", concat(local.reserved_address_errors, local.reserved_duplicate_errors))}."
    }
  }
}

output "profile" {
  value = var.profile
}

output "advisories" {
  value = local.advisories
}
