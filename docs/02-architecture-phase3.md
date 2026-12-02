# Versa Networks Headend IaC — Phase 3 Architecture Proposal
### Architecture + schemas only. No Terraform/OpenTofu resource code.

**Builds on:** Phase 1–2 Rev 2 baseline (decisions DR‑1…DR‑16). **Scope (§39 Phase 3):** root‑deployment boundaries, repository organization, module boundaries, provider implementation strategy, profile storage, input schema, validation strategy, image lifecycle, state strategy, secret‑management, testing strategy, and the Ansible integration contract. Schemas are expressed as JSON Schema / typed structures / example documents — **no HCL resource blocks**, per the assignment.

**Guiding invariants (from Rev 2):** OpenTofu‑primary, Terraform‑compatible · one environment type + one administrative boundary per root deployment · provider‑neutral logical intent separated from provider implementation · images user‑supplied · `fips_mode` explicit flag · uniform `admin`/`versa123` bootstrap (Ansible rotates) · per‑node public IP for 443, no LBs · **local state only** · all Versa app config is Ansible's job.

---

## 1. Architecture overview — the three‑stage pipeline

The entire solution is one conceptual pipeline, instantiated per root deployment:

```
            ┌─────────────────────────────────────────────────────────────┐
 inputs ───▶│  (A) RESOLVE      (B) PROVISION        (C) ASSEMBLE          │───▶ outputs
 profile    │  core (neutral)   providers/<env>      core (neutral)        │     manifest.json
 image refs │  • load+validate  • preflight/capacity • merge resolved      │     inventory
            │  • map logical→    • network            +  provisioned        │     report.md
            │    physical        • compute           • emit handoff         │     (+ optional YAML)
            │  • static rules    • security                                 │
            │  • naming/tags     • publish (443)                            │
            │  • build intent    • connectivity                             │
            └─────────────────────────────────────────────────────────────┘
                        │                  │                    ▲
                        └── resolved ──────┴──── provisioned ───┘
```

- **(A) Resolve — provider‑neutral core.** Loads the selected profile, validates it and the inputs (all *static* checks: schema, counts, interface order/roles, FIPS naming, Analytics scale, site‑mapping completeness, CIDR math on user‑provided CIDRs, public‑exposure guards), maps logical sites/failure domains to physical locations, applies naming/tag standards, and emits a single **`resolved`** object: the fully validated, provider‑neutral deployment intent.
- **(B) Provision — provider layer.** Consumes `resolved`. First a **preflight** stage reads existing‑resource facts via provider data sources and asserts *dynamic* capacity (available CIDR, free addresses, quotas, zonal capacity) **before any Versa VM is created** (§5). Then it creates networks (or attaches to existing), security controls, compute, public IPs, and inter‑site connectivity, and emits **`provisioned`**: the actual resource facts.
- **(C) Assemble — provider‑neutral core.** Merges `resolved` + `provisioned` into the non‑secret Ansible handoff: `manifest.json`, an Ansible inventory, a human‑readable report, and (optionally) a YAML manifest.

**Why this shape:** it enforces §38 (neutral intent separated from provider implementation) mechanically — the core never references a provider, and each provider only implements one narrow contract. It also places the "stop before creating VMs if the network can't fit the profile" requirement (§5) at a precise, testable seam (the provider **preflight** stage), and it makes the Ansible contract a pure function of `resolved`+`provisioned`, independent of which provider ran.

---

## 2. Root‑deployment boundaries & state topology

**Boundary rule (DR/​§3).** One root deployment = one OpenTofu root configuration + one **local** state file + exactly one environment type + one administrative boundary. It may span multiple physical locations *within* that boundary (regions/AZs/DCs/clusters/hosts).

**One root per environment type.** Rather than dynamically selecting a provider from a variable (an OpenTofu anti‑pattern for provider blocks), each environment type has its own thin root under `roots/<env>/`. A root:
1. declares the single provider + wiring for its environment type (credentials injected via environment/identity, never in code — §11);
2. calls `modules/core` with `(profile, inputs)` → `resolved`;
3. calls `modules/providers/<env>` with `resolved` → `provisioned`;
4. calls `modules/core/manifest` with `(resolved, provisioned)` → outputs.

The root itself contains **no resource logic** — only composition and provider wiring. This keeps the boundary rule structural: an AWS root physically cannot contain ESXi resources.

**State topology (DR‑11).** V1 uses a **single local state file per root deployment**. No remote backend, no locking. Rationale matches the ratified "deploy‑once, hand to Ansible" model. Design seams preserved for the future:
- The backend is **not hardcoded anywhere in the modules** (modules never declare backends; only roots do). Swapping to a remote/encrypted/locked backend later is a root‑level change, no module rework.
- The core→provider→manifest split already isolates "shared infrastructure" creation from "Versa VM" creation *within* the provider module, so a future split into separate states (shared‑infra vs Versa‑VMs) is a refactor of module→root wiring, not a data‑model change.

**Operational guardrails for local state (SEC‑7):** state and plan files are git‑ignored and treated as sensitive; file permissions restricted to the operator; runs are serialized (no locking exists); a documented backup step before destructive operations.

---

## 3. Repository organization

Two repositories: the IaC repo, and a **sibling** image‑preparation repo (image prep must not be a Terraform module — §27).

### 3.1 IaC repository

```
versa-headend-iac/
├── README.md
├── VERSIONS.md                     # OpenTofu min/tested, Terraform range, provider pins (filled in Phase 4)
├── docs/
│   ├── operators/                  # deploy guide; one page per provider
│   ├── contributors/               # dev guide
│   ├── adding-a-provider.md        # the extension recipe (see §5.3)
│   ├── security/                   # posture, security-flow matrix, hardening, public-endpoint policy
│   ├── state.md                    # local-state guidance (§10)
│   └── lifecycle.md                # replace/remove/destroy procedures (§13)
│
├── profiles/                       # provider-NEUTRAL profile catalog (§6)
│   ├── schema/profile.schema.json
│   ├── catalog/
│   │   ├── lab-single-site.yaml
│   │   ├── prod-ha-single-site.yaml
│   │   └── prod-ha-dual-site.yaml
│   └── tests/                      # schema + policy tests for every catalog entry
│
├── schemas/                        # shared, non-TF contracts (§7, §14)
│   ├── input.schema.json           # the tfvars.json input contract
│   ├── resolved.schema.json        # core → provider contract
│   ├── provisioned.schema.json     # provider → manifest contract
│   ├── capabilities.schema.json    # provider capability descriptor
│   ├── manifest.schema.json        # Ansible handoff manifest
│   ├── image-ref.schema.json       # image reference (from image-prep)
│   └── report.template.md          # human-readable report template
│
├── modules/
│   ├── core/                       # provider-NEUTRAL
│   │   ├── profile-loader/         # load + schema-validate profile; merge overrides
│   │   ├── topology-resolver/      # logical→physical mapping; cluster membership; placement; dependency order
│   │   ├── validation/             # all STATIC blocking + advisory rules (§8)
│   │   ├── naming/                 # names, labels, tags (§38)
│   │   └── manifest/               # assemble manifest.json / inventory / report / YAML
│   │
│   └── providers/                  # provider-SPECIFIC; each implements the same contract
│       ├── aws/                    # Priority 1
│       │   ├── capabilities.json   # static capability descriptor
│       │   ├── preflight/          # data-source reads + capacity preconditions (gates compute)
│       │   ├── network/            # VPC/subnets/route tables (create or use_existing)
│       │   ├── security/           # security groups + rules from resolved.security_flows
│       │   ├── compute/            # instances, ENIs, placement/anti-affinity, storage
│       │   ├── publish/            # per-node public IP for 443 (direct_ip)
│       │   └── connectivity/       # inter-site: peering / TGW / S2S VPN
│       ├── kvm/                    # Priority 2
│       ├── proxmox/                # Priority 3
│       ├── vsphere/                # Priority 4
│       └── (azure|gcp|oci|nutanix|openshift)/   # Priorities 5–9 (future)
│
├── roots/                          # one per environment type (thin composition only)
│   ├── aws/
│   ├── kvm/
│   ├── proxmox/
│   └── vsphere/
│
├── examples/
│   ├── aws-lab-single-site/        # example tfvars.json + walkthrough
│   ├── aws-prod-ha-dual-site/
│   └── kvm-lab/
│
├── tests/
│   ├── unit/                       # validation-rule + resolver tests (tofu test)
│   ├── contract/                   # provider conformance to resolved→provisioned
│   └── integration/                # per-provider plan (+ gated apply) smoke tests
│
└── ci/pipelines/                   # fmt, validate, schema-lint, test, plan-on-examples, lockfile check
```

### 3.2 Sibling image‑preparation repository (NOT a TF module — §27)

```
versa-image-prep/
├── download/     # authenticated fetch from Versa sources / object storage / marketplace export
├── verify/       # checksum + provenance validation
├── convert/      # format conversion (qcow2 ↔ raw ↔ vmdk ↔ vhd) — NEVER inside `apply`
├── register/     # provider image registration (AMI import, Azure gallery, vSphere template, Proxmox/Nutanix upload)
├── harden/       # optional image hardening
├── airgap/       # build an offline image bundle for disconnected sites
└── manifest/     # emits image-ref documents (schemas/image-ref.schema.json) that the IaC consumes
```

The IaC consumes **image reference documents** (user‑supplied per DR‑3); it never downloads or converts images during `plan`/`apply`. General‑purpose conversion stays in `versa-image-prep`.

---

## 4. Module boundaries & the core↔provider contract

The architecture stands or falls on three data contracts. These are the stable interfaces; everything else is implementation.

### 4.1 `resolved` — core → provider (the neutral deployment intent)

Emitted by `modules/core` after all static validation and logical→physical resolution. Representative shape (`schemas/resolved.schema.json`):

```jsonc
{
  "schema_version": "1.0",
  "deployment": {
    "name": "hq-headend",
    "environment_type": "aws",
    "admin_boundary_ref": "111122223333",          // account/subscription/project/tenancy/vcenter/...
    "profile": { "name": "prod-ha-dual-site", "version": "1.0.0", "custom": false },
    "release_family": "23.1",
    "fips_mode": false,
    "tags": { "owner": "netops", "env": "prod" }
  },
  "sites": [
    { "logical": "primary",   "failure_domain": "fd-a", "physical": { "region": "us-east-1", "zone": "us-east-1a" } },
    { "logical": "secondary", "failure_domain": "fd-b", "physical": { "region": "us-west-2", "zone": "us-west-2a" } },
    { "logical": "arbiter",   "failure_domain": "fd-c", "physical": { "region": "us-east-2", "zone": "us-east-2a" } }
  ],
  "networks": [
    { "role": "MGMT", "site": "primary", "ownership": "create", "cidr": "10.10.0.0/24", "public": false },
    { "role": "WAN1", "site": "primary", "ownership": "use_existing", "existing_ref": "subnet-0abc", "public": true }
    // roles: MGMT|CTRL|REPL|WAN1|WAN2|LAN1|LAN2|DMZ
  ],
  "nodes": [
    {
      "id": "dir-pri-1",
      "component_type": "director",
      "app_role": "director",
      "arbiter": false,
      "cluster": { "id": "dir-cluster-1", "role": "primary" },   // role: primary|secondary|arbiter|member|standalone
      "site": "primary", "failure_domain": "fd-a",
      "sizing": { "cpu": 16, "memory_gb": 64, "storage": [ { "name": "root", "gb": 200 } ] },
      "image_ref": { "$ref": "image-ref: director-23.1" },
      "interfaces": [
        { "pos": 0, "name": "eth0", "vos_index": null, "role": "MGMT", "network": "MGMT@primary",
          "address_mode": "static", "static_ip": "10.10.0.11", "public": true, "publish_mechanism": "direct_ip" },
        { "pos": 1, "name": "eth1", "vos_index": null, "role": "CTRL", "network": "CTRL@primary",
          "address_mode": "static", "static_ip": "10.10.1.11", "public": false }
      ],
      "dependency_order": 10
    }
    // Layouts: docs/03-interface-layout.md.
    // Controller/Service-VNF: vni-0/0=CTRL (pos 1), vni-0/1=WAN1 (pos 2).
    // Hub/SASE 3-if: vni-0/0=WAN1 (pos 1), vni-0/1=LAN1 (pos 3; pos 2 unused).
    // Hub 4-if: vni-0/0=WAN1, vni-0/1=WAN2 (pos 2), vni-0/2=LAN1 (pos 3).
    // VMS: eth0=MGMT (pos 0), eth1=CTRL southbound (pos 1). No WAN NIC, not a public endpoint.
  ],
  "security_flows": [ /* the §13 rows, resolved to concrete CIDRs/SG refs at provision time */ ],
  "public_endpoints": [ { "node": "dir-pri-1", "interface": "eth0", "port": 443, "mechanism": "direct_ip" } ],
  "admin_access": {
    "ssh_public_enabled": false, "admin_cidrs": [],
    "ansible_runner_cidrs": ["10.99.0.0/24"],
    "primary_director": "dir-pri-1",
    "ssh_username": "admin"                         // password NEVER present here
  },
  "capacity_requirements": [
    { "network": "MGMT@primary", "min_free_addresses": 6, "min_prefix": 27 },
    { "public_ip_count": 3, "security_group_count": 5, "max_interfaces_any_node": 4 }
  ]
}
```

### 4.2 `capabilities` — provider capability descriptor (static, per provider)

`modules/core/validation` reads each provider's descriptor to reject infeasible requests **before** provisioning. Representative shape (`schemas/capabilities.schema.json`):

```jsonc
{
  "environment_type": "aws",
  "image_formats": ["ami"],
  "network": { "can_create": true, "can_add_children_to_existing": true, "static_ip_assignment": true },
  "public": { "can_assign_public_ip": true, "publish_mechanisms": ["direct_ip"] },     // V1: direct_ip only
  "intersite": {
    "can_create": ["vpc_peering", "transit_gateway", "site_to_site_vpn"],
    "must_preexist": ["direct_connect"],
    "requires_external_platform": []
  },
  "placement": { "anti_affinity": true, "failure_domain_types": ["availability_zone", "region"] },
  "limits": { "max_interfaces_per_instance": 15 }
}
```

### 4.3 `provisioned` — provider → manifest (actual resource facts)

Emitted by each provider layer; consumed only by `modules/core/manifest`. Representative shape (`schemas/provisioned.schema.json`):

```jsonc
{
  "schema_version": "1.0",
  "nodes": [
    {
      "id": "dir-pri-1",
      "instance_id": "i-0abc123",
      "hostname": "hq-dir-pri-1",
      "mgmt_address": "10.10.0.11",
      "placement": { "region": "us-east-1", "zone": "us-east-1a" },
      "interfaces": [
        { "name": "eth0", "role": "MGMT", "private_ip": "10.10.0.11", "public_ip": "52.1.2.3", "network_id": "subnet-0mgmt" },
        { "name": "eth1", "role": "CTRL", "private_ip": "10.10.1.11", "public_ip": null, "network_id": "subnet-0ctrl" }
      ],
      "security_control_ids": ["sg-0dir"]
    }
  ],
  "networks":     [ { "role": "MGMT", "network_id": "subnet-0mgmt", "route_table_id": "rtb-0", "ownership": "create" } ],
  "connectivity": [ { "type": "transit_gateway", "id": "tgw-0", "owner": "this_deployment" } ],
  "public_endpoints": [ { "node": "dir-pri-1", "public_ip": "52.1.2.3", "port": 443 } ]
}
```

**Contract rule:** the core references **no** provider; providers reference **no** core internals — only these three schemas cross the boundary. This is what the `tests/contract/` suite enforces (§12).

---

## 5. Provider implementation strategy

### 5.1 Uniform contract, isolated differences

Every provider module accepts `resolved` and returns `provisioned`, and ships a static `capabilities.json`. All provider divergence lives behind the descriptor + the module's internal implementation. The core adapts behavior to declared capabilities rather than to provider names, so it never "pretends providers are identical" (§38) yet needs no provider‑specific branches.

### 5.2 Priority & rollout (DR‑6)

Fixed by the brief: **AWS → KVM → Proxmox → vSphere**; then recommended **Azure → GCP → OCI → Nutanix → OpenShift/KubeVirt**. AWS is the reference implementation for the contract; KVM proves the on‑prem/qcow2 path; Proxmox and vSphere follow; cloud wave (Azure/GCP/OCI) reuses AWS patterns; Nutanix (Prism) and KubeVirt (VMs‑on‑K8s) are most divergent and land last. Candidate providers per environment are catalogued in Rev 2 §10; **version pins are deliberately deferred to Phase 4** (§7 of the brief) and recorded in `VERSIONS.md`.

### 5.3 The "add a provider" recipe (`docs/adding-a-provider.md`)

A new provider requires only:
1. `modules/providers/<env>/capabilities.json` — declare formats, network/public/intersite/placement abilities, limits.
2. Implement the sub‑stages: `preflight`, `network`, `security`, `compute`, `publish`, `connectivity`, consuming `resolved`, returning `provisioned`.
3. `roots/<env>/` — thin composition + provider wiring.
4. Add `tests/contract/<env>` conformance and at least one `examples/<env>-lab`.
5. Update `docs/operators/<env>.md`.

No change to the core, profiles, or schemas is needed to add a provider — that is the extensibility acceptance test.

### 5.4 Inter‑site connectivity ownership (§19)

The provider descriptor's `intersite` block drives validation: if a profile needs created connectivity the provider `can_create`, the connectivity submodule builds it and tags `owner: this_deployment`; if it's in `must_preexist`, the input must supply an existing reference (`owner: pre_existing`); virtualization providers (KVM/Proxmox/vSphere/Nutanix/OpenShift) generally cannot create physical/WAN DCI, so their descriptors leave `can_create` empty and require pre‑existing underlay. Every connectivity object's owner is recorded in `provisioned` and surfaced in the report.

---

## 6. Profile catalog & schema

**Storage (ratified §14):** a separate, schema‑validated catalog under `profiles/catalog/` (YAML for human editing; JSON accepted), validated by `profiles/schema/profile.schema.json` in CI and at load time. Provider‑neutral, diff‑reviewable, testable without credentials. Profiles inherit S‑02 sizing tiers rather than inventing numbers. Custom profiles use the same schema with `custom: true`.

Representative `profile.schema.json` (JSON Schema 2020‑12, abridged to key structures):

```jsonc
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "title": "Versa headend deployment profile",
  "type": "object",
  "required": ["name","version","release_applicability","fips_capable","sites","components","networks"],
  "properties": {
    "name": { "type": "string" },
    "version": { "type": "string" },
    "description": { "type": "string" },
    "custom": { "type": "boolean", "default": false },
    "release_applicability": { "type": "array", "items": { "enum": ["23.1"] } },
    "provider_restrictions": { "type": "array", "items": { "type": "string" } },   // empty = all
    "fips_capable": { "type": "boolean" },
    "sites": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["logical","failure_domain","required"],
        "properties": {
          "logical": { "type": "string" },              // primary|secondary|tertiary|arbiter|...
          "failure_domain": { "type": "string" },
          "required": { "type": "boolean" }
        }
      }
    },
    "components": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["component_type","count","site"],
        "properties": {
          "component_type": { "enum": ["director","director_arbiter","concerto","concerto_arbiter",
                                        "analytics","service_vnf","controller","hub_controller","vms"] },
          "app_role": { "type": "string" },
          "count": { "type": "integer", "minimum": 0 },
          "site": { "type": "string" },
          "cluster_id": { "type": "string" },
          "cluster_role": { "enum": ["primary","secondary","arbiter","member","standalone"] },
          "analytics_personality": { "enum": ["analytics","search","log_forwarder","aggregator","standalone"] },
          "hub_interface_layout": { "enum": ["three_if","four_if"] },
          "sizing_ref": { "type": "string" },            // → S-02 tier
          "storage_ref": { "type": "string" }
        }
      }
    },
    "networks": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["role","site"],
        "properties": {
          "role": { "enum": ["MGMT","CTRL","REPL","WAN1","WAN2","LAN1","LAN2","DMZ"] },
          "site": { "type": "string" },
          "public": { "type": "boolean", "default": false }
        }
      }
    },
    "public_endpoints": {
      "type": "array",
      "items": {
        "type": "object",
        "properties": {
          "component_type": { "type": "string" },
          "port": { "const": 443 },
          "publish_mechanism": { "enum": ["direct_ip"] }   // V1: direct_ip only (DR-10)
        }
      }
    },
    "overrides_allowed": { "type": "array", "items": { "type": "string" } },
    "availability_notes": { "type": "string" }
  }
}
```

**Encoded profile rules** (validated by the core against this schema + the rule catalog in §8): Director counts by release (DR‑1), Concerto ≤9 (C‑11), Analytics ≤4 analytics + ≤2 search + ≤8 log‑forwarders per site and ≤2 sites (DR‑16), Hub interface layouts (DR‑7), etc. Custom profiles must still pass all structural + capability checks and carry the acknowledgment flag (§16).

---

## 7. Input schema

**Format (§34):** human‑authored `.tfvars` (HCL) and generated `.tfvars.json`; the two are interchangeable and validated against the same `input.schema.json`. Credentials/secrets are **never** in tfvars — provider creds via environment/identity, bootstrap password out‑of‑band (§11).

Representative annotated input (`examples/aws-lab-single-site/terraform.tfvars.json`):

```jsonc
{
  "deployment_name": "hq-lab",
  "environment_type": "aws",
  "admin_boundary_ref": "111122223333",

  "profile": { "name": "lab-single-site", "version": "1.0.0" },   // or { "custom_profile_path": "./my-profile.yaml", "custom_acknowledged": true }
  "release_family": "23.1",
  "fips_mode": false,

  "site_mapping": {                                                // logical → physical (DR/§14)
    "primary": { "region": "us-east-1", "zone": "us-east-1a" }
  },

  "networks": {
    "MGMT@primary": { "ownership": "create",       "cidr": "10.20.0.0/24" },
    "CTRL@primary": { "ownership": "create",       "cidr": "10.20.1.0/24" },
    "WAN1@primary": { "ownership": "use_existing", "existing_ref": "subnet-0wan", "public": true }
  },

  "images": {                                                      // user-supplied (DR-3)
    "director":   { "identifier": "ami-0dir23", "format": "ami", "version": "23.1.1", "checksum": "sha256:..." },
    "analytics":  { "identifier": "ami-0ana23", "format": "ami", "version": "23.1.1", "checksum": "sha256:..." },
    "controller": { "identifier": "ami-0vos23", "format": "ami", "version": "23.1.1", "checksum": "sha256:..." }
  },

  "public_exposure": {
    "director_https_public": true,                                 // opens 443/tcp per-node (DR-10)
    "ssh": { "public_enabled": false, "admin_cidrs": [] }          // default off; enabling requires non-0.0.0.0/0 CIDRs (SEC-2)
  },

  "ansible_runner_cidrs": ["10.99.0.0/24"],

  "tags": { "owner": "netops", "cost-center": "1234" },

  "provider_options": { /* optional, provider-namespaced, never required for the neutral model (§38) */ }
}
```

`input.schema.json` enforces types, enums, and cross‑field requirements (e.g., `ssh.public_enabled=true` ⇒ non‑empty `admin_cidrs` with no `0.0.0.0/0`; every profile‑required logical site present in `site_mapping`).

---

## 8. Validation strategy

Two tiers (§36): **blocking** (fails `plan`/`apply`; used for known‑invalid/unsafe) and **advisory** (warning surfaced in the report; used for what can't be conclusively verified pre‑deploy). Warnings are never a substitute for a blocking rule where one is possible.

**Where each runs:**
- **Schema layer** — profile + input validated against JSON Schema (CI + load time).
- **Core static layer** (`modules/core/validation`) — everything computable without provider data: counts, roles, interface order/roles, FIPS naming, Analytics scale, site‑mapping completeness, failure‑domain independence, CIDR math on supplied CIDRs, public‑exposure guards, capability feasibility.
- **Provider preflight layer** (`modules/providers/<env>/preflight`) — everything requiring provider data sources: available CIDR/free addresses in *existing* networks, quotas (public IPs, SGs, ENIs), zonal capacity. These assert as **preconditions that gate compute**, so provisioning **stops before any Versa VM** if the network can't fit (§5), with the required explanation (which requirement, which resource, how much is needed, whether an added subnet or a new network resolves it).
- **Advisory layer** — surfaced via `check` blocks and the report (e.g., end‑to‑end inter‑site reachability that the provider can't prove pre‑deploy — flagged prominently per §18).

**Mechanisms (OpenTofu/Terraform, named — not coded here):** JSON Schema validation in CI; `variable` validation blocks; module `precondition`/`postcondition`; `check` blocks for advisory assertions; data‑source reads at plan time for capacity.

**Blocking rule catalog (v0):**

| ID | Rule | Source | Layer |
|---|---|---|---|
| BR‑01 | `release_family` is 23.1. Director count ≤4 members + ≤1 arbiter. Concerto images are 13.1; VMS images are 5.3 | DR‑1 | core |
| BR‑02 | Concerto cluster ≤9 (≤4P + ≤4S + ≤1 arbiter); valid PSA/all‑primary shape | C‑11 | core |
| BR‑03 | Analytics ≤4 analytics + ≤2 search + ≤8 log‑forwarders **per site**; ≤2 sites (≤28 total) | DR‑16 | core |
| BR‑04 | Interface Pos order matches `docs/03-interface-layout.md`. Controller/Service‑VNF: pos 0 `eth0`=MGMT, pos 1 `vni-0/0`=CTRL, pos 2 `vni-0/1`=WAN1. Hub and SASE 3‑if: pos 0 MGMT, pos 1 `vni-0/0`=WAN1, pos 3 `vni-0/1`=LAN1 (pos 2 unused). Hub 4‑if: pos 2 `vni-0/1`=WAN2 and pos 3 `vni-0/2`=LAN1; `vni-0/2` only when `vni-0/1`=WAN2; Hub has ≥1 LAN. VMS: pos 0 mgmt=MGMT, pos 1 southbound=CTRL (no WAN, no public NIC). Director `eth0`=MGMT, `eth1`=CTRL. Analytics `eth0`=MGMT, `eth1`=CTRL. **Pos order exact** | DR‑7 / DR‑12 / DR‑14 | core |
| BR‑05 | FIPS naming: if `fips_mode` true, Director/Analytics/Concerto image names contain `fips`; if false, none do (VMS/VOS exempt) | DR‑4/13 | core |
| BR‑06 | Every profile‑required logical site present in `site_mapping` | §14 | core |
| BR‑07 | Redundant cluster members not co‑located in one failure domain | §14 | core |
| BR‑08 | No duplicate IPs; no unsupported overlaps; valid gateways/subnets; valid CIDRs | §17 | core |
| BR‑09 | SSH public ⇒ explicit enable + admin CIDRs + reject `0.0.0.0/0` | §22 | core |
| BR‑10 | Provider+combo supported (image format, publish mechanism, intersite need vs capability) | §38 | core+cap |
| BR‑11 | Existing network can fit profile (free addresses, subnet sizes, quotas, zonal capacity) — **gates VM creation** | §5 | provider preflight |
| BR‑12 | VMS node count ∈ {1 (lab)} ∪ {≥3 (HA)} | DR‑15 | core |

**Advisory rule catalog (v0):** version mismatch across DCA (AR‑01, DR‑2 — record + warn, never block); inter‑site reachability not provable pre‑deploy (AR‑02, §18); custom‑profile "not Versa‑validated" notice (AR‑03, §16); missing image checksum/metadata (AR‑04, DR‑3); public‑443 endpoints prominently listed (AR‑05, §21 — informational but mandatory in the report).

---

## 9. Image lifecycle

- **Preparation (sibling repo, §27):** authenticated download → checksum/provenance verification → optional conversion → provider registration → optional hardening → emits **image‑ref documents**. Conversion never occurs during `plan`/`apply`.
- **Image‑ref contract** (`schemas/image-ref.schema.json`):

```jsonc
{
  "component_type": "director",
  "release_family": "23.1",
  "identifier": "ami-0dir23",          // AMI id / gallery URI / template name / qcow2 path / OVA path
  "format": "ami",                      // ami|vhd|qcow2|ova|ovf|iso|image
  "version": "23.1.1",
  "build": "23.1.1-XYZ",
  "checksum": "sha256:...",             // required for non-native/local formats; may be absent for marketplace refs
  "fips": false,
  "provenance": "versa-portal:2026-07",
  "provider_location": "us-east-1"      // for cross-location copy needs
}
```

- **IaC responsibilities (§26):** select the prepared reference (from `images` input, DR‑3), validate available metadata + checksum where possible, register/upload/copy **only where a provider reliably supports it as a resource** (not conversion), reuse registered images, create instances from them. **Warn** on missing checksum/metadata (AR‑04).
- **Air‑gapped:** `versa-image-prep/airgap` builds an offline bundle; the IaC points at local references and local provider/module mirrors (§28); nothing reaches out during apply.

---

## 10. State strategy

- **V1: local state only, one file per root deployment** (DR‑11). Modules declare no backend; only roots do — so adopting a remote/encrypted/locked backend later is a root‑level change.
- **Protection (SEC‑7):** git‑ignore state + plan files; restrict permissions; serialize runs (no locking); back up before destructive operations. Because bootstrap is password‑only with a well‑known credential *not passed to any resource*, the bootstrap secret should **not** appear in state; the report/state guidance still enumerates any provider values that are inherently sensitive so operators protect the file accordingly.
- **Separation:** single state per deployment in V1 (matches deploy‑once model). The shared‑infra vs Versa‑VM seam already exists inside the provider module, so a later split is a wiring refactor, not a redesign. Remote/encrypted/locked/versioned state and per‑site/per‑classification splits are explicitly a **future‑version** enhancement (Q‑D10).

---

## 11. Secret‑management approach

| Secret | V1 handling |
|---|---|
| **Provider credentials** | Environment variables or provider‑native identity (instance profile / workload identity / service principal). **Never** in tfvars or VCS (§30). |
| **Bootstrap password** | **Not handled by Terraform at all** (SEC‑5). Not injected, not an input to any resource, not in state/outputs/inventory/report/logs. The manifest carries **`ssh_username: admin` only**. Defaults differ by component (Concerto 13.1+ ≠ `versa123`) — see `docs/security/bootstrap-credentials.md`. The Ansible runner receives the correct password via its own secret mechanism and rotates it immediately (DR‑8/9). |
| **Any sensitive input/output** | Marked sensitive; excluded from the human report and manifest. |
| **State exposure** | Minimized by the password‑only bootstrap design; documented where a provider inherently persists sensitive values; local state protected per §10. |
| **Air‑gapped** | Secrets sourced from a local secret store / env; no external calls. |

---

## 12. Testing strategy & CI

- **Unit (`tests/unit/`, `tofu test`):** each blocking/advisory rule (BR‑/AR‑) with passing + failing fixtures; topology‑resolver mapping and cluster‑membership/placement logic; naming/tag output.
- **Profile tests (`profiles/tests/`):** every catalog entry validates against `profile.schema.json` and passes the encoded rules; custom‑profile fixtures exercise the acknowledgment + "not Versa‑validated" path.
- **Contract (`tests/contract/`):** each provider module, given a canonical `resolved`, produces a `provisioned` conforming to `provisioned.schema.json` (plan‑level/mock — no cloud spend). This is the extensibility gate: a new provider must pass the same contract tests.
- **Integration (`tests/integration/`):** per‑provider `plan` on the examples; **gated** `apply` smoke tests behind an opt‑in flag/credentials, starting with AWS lab.
- **CI (`ci/pipelines/`):** Implemented for V1 (Phase 6): `fmt` check → JSON Schema lint (`tools/validate_schemas.py`, `validate_fixtures.py`) → `tofu validate` on roots via `ci/pipelines/fmt-validate.sh`. **Conftest** plan policy gates live under `ci/policy/`; GitHub Actions in `.github/workflows/ci.yml`. Still aspirational vs architecture: `tofu test`, plan-on-all-examples in CI, lockfile consistency job — add when lockfiles are committed and mirrors are stable.

---

## 13. Destructive‑change protection & lifecycle procedures (§31)

- **Default guards:** `prevent_destroy` lifecycle on Versa nodes and critical supporting infra (networks holding the deployment, security controls); `create_before_destroy` where safe; preconditions that refuse replacement unless an explicit flag is set.
- **Explicit intent flags (confirmation variables):** e.g., `allow_node_replace`, `allow_node_remove`, `allow_site_destroy`, `allow_deployment_destroy` — all default false; each gates the corresponding destructive path and is displayed prominently in the plan.
- **Controlled procedures (`docs/lifecycle.md`):** documented steps to (1) replace a node, (2) remove a node, (3) destroy a site, (4) destroy a deployment — each pairing the flag with a pre‑op backup/snapshot step and a plan review. Application‑level cluster‑member replacement remains Ansible's job (§32); Terraform only handles the infra lifecycle.
- **Boundary reminder:** infrastructure drift/replace is distinct from Versa config drift, cluster health, or Ansible failures (§32) — the report labels each accordingly.

**Implementation note (Phase 7):** Versa **node VMs** on proven providers (AWS, Azure, Proxmox) use `lifecycle { prevent_destroy = true }` as a **literal** (OpenTofu cannot reference variables there). Root confirmation variables remain for operator intent; break-glass replace/destroy is documented in `docs/lifecycle.md`. Automated provider snapshots (Q‑D6 remainder) are still future work. See `docs/08-implementation-status.md`.

---

## 14. Ansible integration contract

`modules/core/manifest` emits four artifacts from `resolved`+`provisioned` (§35). The manifest is **versioned** (`schema_version`) so the Ansible side can pin to it.

### 14.1 `manifest.json` (non‑secret handoff) — `schemas/manifest.schema.json`

```jsonc
{
  "schema_version": "1.0",
  "deployment": {
    "name": "hq-headend", "environment_type": "aws", "admin_boundary_ref": "111122223333",
    "profile": { "name": "prod-ha-dual-site", "version": "1.0.0", "custom": false },
    "release_family": "23.1", "fips_mode": false, "generated_at": "2026-07-17T00:00:00Z"
  },
  "ansible_access": {
    "path": "runner -> primary_director -> other_components",     // §24
    "primary_director": "dir-pri-1",
    "primary_director_mgmt_address": "10.10.0.11",
    "ssh_username": "admin",                                       // NO password
    "runner_source_cidrs": ["10.99.0.0/24"],
    "components_reachable_only_via_primary_director": ["ana-*","ctrl-*","hub-*","vms-*"],
    "bastion_or_proxy": null
  },
  "nodes": [
    {
      "id": "dir-pri-1",
      "component_type": "director", "component_role": "director",
      "analytics_personality": null, "arbiter": false,
      "cluster": { "id": "dir-cluster-1", "role": "primary" },
      "dependency_order": 10,
      "hostname": "hq-dir-pri-1", "instance_id": "i-0abc123",
      "site": "primary", "failure_domain": "fd-a",
      "physical": { "region": "us-east-1", "zone": "us-east-1a" },
      "mgmt_address": "10.10.0.11",
      "interfaces": [
        { "name": "eth0", "role": "MGMT", "private_ip": "10.10.0.11", "public_ip": "52.1.2.3", "nat": null, "network_id": "subnet-0mgmt" },
        { "name": "eth1", "role": "CTRL", "private_ip": "10.10.1.11", "public_ip": null, "nat": null, "network_id": "subnet-0ctrl" }
      ],
      "public_addresses": ["52.1.2.3"],
      "image": { "identifier": "ami-0dir23", "format": "ami", "version": "23.1.1", "release_family": "23.1", "checksum": "sha256:...", "fips": false },
      "resource_profile": { "cpu": 16, "memory_gb": 64, "storage_gb": 200 },
      "security_control_ids": ["sg-0dir"],
      "ownership_mode": "create",
      "ansible_groups": ["directors","directors_primary","site_primary"],
      "ansible_host_vars": { "versa_role": "director", "cluster_role": "primary" }
    }
    // ...one entry per node; VOS nodes carry component_role controller|hub_controller|service_vnf from the SAME image
  ],
  "connectivity": [ { "type": "transit_gateway", "id": "tgw-0", "owner": "this_deployment" } ],
  "public_endpoints": [ { "node": "dir-pri-1", "public_ip": "52.1.2.3", "port": 443 } ],
  "custom_profile_warning": null                                  // set + prominent when profile.custom = true
}
```

Excluded by contract (§35): passwords, private keys, tokens, provider credentials, any secret.

### 14.2 Ansible inventory

Generated from the manifest: groups by component type, cluster role, site, and Analytics personality (e.g., `directors`, `directors_primary`, `concerto`, `analytics_search`, `controllers`, `hub_controllers`, `vms`, `site_primary`, `site_secondary`); `host_vars` carry mgmt address, interface roles/addresses, image/version, cluster role, and `ansible_ssh_user: admin`. The password is supplied to Ansible separately (§11).

### 14.3 Human‑readable report (`report.template.md`, §36)

Renders, before apply and after: selected profile (+ custom warning), logical topology, logical→physical mapping, component counts/roles, Analytics personalities, interface assignments with Pos order, created vs reused networks, **per‑node public endpoints (prominent)**, security rules (from the flow matrix), image selections + FIPS status, sizing/storage, inter‑site connectivity + owner, Ansible access path, existing vs managed resources, and resources protected from destruction.

### 14.4 Optional YAML manifest

Same content as `manifest.json`, emitted as YAML if the Ansible side prefers it (Q‑D4) — Terraform producing a YAML *output* is fine even though YAML isn't a TF *input* (§35).

**Implementation (Phase 7):** `modules/core/manifest` writes `manifest.yaml` alongside `manifest.json` under `out/<deployment>/`.

---

## 15. Plan / review workflow (§36)

1. `plan` runs the core (static validation) + provider preflight (capacity). Any BR‑ failure stops here with a specific explanation.
2. The **report** is generated from `resolved` (pre‑provision) so the operator reviews the fully resolved deployment — topology, mapping, public exposure, security, images, protected resources — before anything is created.
3. Advisory warnings (AR‑) are shown but do not block.
4. Explicit `apply` provisions; capacity preconditions still gate VM creation at apply time (defense in depth).
5. Post‑apply, the manifest/inventory/report are refreshed with actual `provisioned` facts for the Ansible handoff.

No automatic remediation; apply is always explicit (§32).

---

## 16. Phase 4 entry criteria (what gets built first)

Per §39 Phase 4, the first implementation is **one narrow, end‑to‑end path**, not all providers:

- **Target:** `roots/aws/` + `modules/core/*` + `modules/providers/aws/*`, profile `lab-single-site`, release 23.1, single site, `create` networks, `use_existing` supported, per‑node public 443, SSH default‑off, local state.
- **Definition of done for Phase 4:** `plan`→`apply`→reachable nodes at `admin`/`versa123` from the primary Director; `manifest.json` + inventory + report emitted and schema‑valid; contract tests green; capacity precondition demonstrably blocks a too‑small existing subnet (BR‑11).
- **Then Phase 5** adds KVM → Proxmox → vSphere → cloud wave, each proven against the same contract + `VERSIONS.md` pins finalized after compatibility testing (Q‑D1).

---

## 17. Implementation progress (post–Phase 3)

This section records delivery after the architecture proposal; detail lives in `docs/08-implementation-status.md`.

| Milestone | Outcome |
|---|---|
| Phase 4 | AWS `lab-single-site` plan/apply/handoff proven |
| Phase 5 | All nine DR‑6 env types scaffolded; live apply on AWS, Proxmox, Azure; others await labs |
| Phase 6 | `ci/pipelines/`, Conftest policy, `docs/lifecycle.md`, `docs/airgap.md`, `VERSIONS.md`, GitHub Actions |
| Phase 7 | `prevent_destroy` on proven node VMs, `manifest.yaml`, `prod-ha-single-site` profile, `docs/operators/import-ownership.md`, topology HA node IDs |

Phases 6–7 were **not** required to prove every Phase 5 scaffold (owner decision). Deferred items (remote state, LBs, Q‑D3/Q‑D6/Q‑D9/Q‑D10, Versa app config) remain as in §17 of the requirements doc.

---

## Appendix — schema index (maps to repo files)

| Schema | File | Role |
|---|---|---|
| Profile | `profiles/schema/profile.schema.json` | Catalog + custom‑profile validation (§6) |
| Input | `schemas/input.schema.json` | `.tfvars.json` contract (§7) |
| Resolved | `schemas/resolved.schema.json` | core → provider (§4.1) |
| Capabilities | `schemas/capabilities.schema.json` | provider descriptor (§4.2) |
| Provisioned | `schemas/provisioned.schema.json` | provider → manifest (§4.3) |
| Image‑ref | `schemas/image-ref.schema.json` | image‑prep → IaC (§9) |
| Manifest | `schemas/manifest.schema.json` | Ansible handoff (§14.1) |
| Report | `schemas/report.template.md` | human report (§14.3) |

*End of Phase 3 architecture proposal. No Terraform/OpenTofu resource code is included, per the assignment. The schema blocks above are the v0 baseline, ready to be extracted into the repository files shown in §3.*
