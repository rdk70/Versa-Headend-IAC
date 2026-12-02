# Versa Networks Headend — Infrastructure as Code

OpenTofu-primary (Terraform-compatible) IaC that **provisions** configurable Versa Networks headend infrastructure and performs only minimal bootstrap.
A **separate Ansible project** performs all Versa application configuration.

> **AI agents:** start with [`CLAUDE.md`](./CLAUDE.md) — it has the current status, the non-negotiable rules, and the immediate task.

## Status

| Phase | Scope | State |
|---|---|---|
| 1 & 2 | Research + ratified requirements | ✅ Complete → `docs/01-requirements-rev2.md` |
| 3 | Architecture + schemas | ✅ Complete → `docs/02-architecture-phase3.md`, `schemas/` |
| 4 | First end-to-end path (AWS `lab-single-site`) | ✅ Complete — applied in lab |
| 5 | Provider expansion (all 9 DR-6 envs) | ✅ Scaffold complete — live: AWS, Proxmox, Azure |
| 6 | Hardening, CI, policy, air-gap | ✅ Complete → `docs/06-phase6.md` |
| 7 | V1 completeness (lifecycle, YAML, HA profile) | ✅ Complete → `docs/07-phase7.md` — tagged `v1.0.0` |

## What it does (and doesn't)

You describe a headend in one variables file: which **profile** (node footprint), which **environment** (AWS, Azure, Proxmox, …), which **images**, and which **networks**.
One `tofu apply` then:

1. **Resolves** the profile into a concrete node list (Director, Analytics, Controller, Concerto, VMS), with sizing, names, and network attachments, and checks it against Versa's deployment rules (node-count limits, FIPS image naming, SSH exposure, and so on).
2. **Provisions** networks, security groups/firewalls, VMs, and per-node public IPs for HTTPS 443 in the target environment.
3. **Writes a handoff** to `out/<deployment_name>/` that the Ansible project consumes.

It does **not** configure Versa software: clustering, HA, certificates, password rotation, and Secure-Mode/FIPS enablement are all done by Ansible afterwards.
It also never handles the Versa bootstrap password.

## Prerequisites

- [OpenTofu](https://opentofu.org/docs/intro/install/) (Terraform also works).
  Tested versions are in `VERSIONS.md`.
- Python 3 with `jsonschema` and `pyyaml`, for the offline validators: `python -m pip install jsonschema pyyaml`
- Credentials for your target environment, supplied through that platform's normal mechanism (CLI login, environment variables, or instance identity).
  **Never** put them in a tfvars file.
- Versa images already uploaded/registered in the target environment (AMI, managed image, qcow2 on a datastore, …).
  Image preparation lives in the sibling `versa-image-prep` project.
- For air-gapped sites, mirror providers first: `docs/airgap.md`.

## How to use it

### 1. Pick an environment

Each environment has a composition root under `roots/`, a starting tfvars under `examples/`, and an operator guide with connection details and lab lessons.

| Environment | Root | Image format | Credentials | Status |
|---|---|---|---|---|
| AWS | `roots/aws` | `ami` | AWS SSO / `AWS_PROFILE` / env keys — `examples/aws-lab-single-site/README.md` | Proven |
| Azure | `roots/azure` | `vhd` | `az login` or `ARM_*` env vars — `docs/operators/azure.md` | Proven |
| Proxmox | `roots/proxmox` | `qcow2`, `iso`, `image` | Password prompted by `scripts/proxmox-plan.ps1` — `docs/operators/proxmox.md` | Proven |
| KVM | `roots/kvm` | `qcow2` | SSH keys for `qemu+ssh://` — `docs/operators/kvm.md` | Scaffold |
| GCP | `roots/gcp` | `image` | `gcloud auth application-default login` — `docs/operators/gcp.md` | Scaffold |
| OCI | `roots/oci` | `image` | `~/.oci/config` or `OCI_*` — `docs/operators/oci.md` | Scaffold |
| vSphere | `roots/vsphere` | `ova`, `ovf`, `iso` | `VSPHERE_*` env vars — `docs/operators/vsphere.md` | Scaffold |
| Nutanix | `roots/nutanix` | `qcow2`, `ova`, `image` | `NUTANIX_*` env vars — `docs/operators/nutanix.md` | Scaffold |
| OpenShift | `roots/openshift` | `qcow2`, `image` | `KUBECONFIG` — `docs/operators/openshift.md` | Scaffold |

"Scaffold" roots validate and plan but have not yet been applied against a real lab; expect to fix provider-specific issues on first use.

One deployment targets exactly **one** environment and **one** administrative boundary (one AWS account, Azure subscription, vCenter, …).

### 2. Pick a profile

Profiles in `profiles/catalog/` define the node footprint.
Node sizing comes from `profiles/sizing/` (values are placeholders; replace them with your SE's numbers before production).

| Profile | Nodes |
|---|---|
| `lab-single-site` v1.1.0 | 1× Director, 1× Analytics (standalone), 1× Controller, 1× Concerto, 1× VMS |
| `prod-ha-single-site` v1.1.0 | 3× Director (primary, secondary, arbiter), 2× Analytics (analytics + search), 2× Controller, 3× Concerto (primary, secondary, arbiter), 2× Service VNF, 3× VMS (1 control + 2 workers), 1× SASE Gateway |

Both are release family 23.1 only. Concerto images are 13.1 (for example 13.1.1). VMS images are 5.3 (for example 5.3.1).
A custom profile is possible with `"profile": { "custom_profile_path": "...", "custom_acknowledged": true }`; the report flags it as not Versa-validated.

### 3. Write your deployment file

Copy the example for your environment to a file of your own.
Any `*.tfvars.json` outside `examples/` is git-ignored:

```powershell
Copy-Item examples/aws-lab-single-site/terraform.tfvars.json deployments/hq-lab.tfvars.json
```

Then edit it.
The fields are described below (full contract: `schemas/input.schema.json`).
Required fields are `deployment_name`, `environment_type`, `admin_boundary_ref`, `profile`, `release_family`, and `site_mapping`; `ansible_runner_cidrs` is also enforced at plan time.

- **`deployment_name`** — Unique name for this deployment.
  It prefixes resource names and becomes the `out/<deployment_name>/` folder.
- **`environment_type`** — Must match the root you run (`aws`, `azure`, `proxmox`, …).
- **`admin_boundary_ref`** — Identifies the single account/subscription/cluster this deployment lives in.
  It is recorded in the manifest and report so reviewers and Ansible know where the nodes are; it is **not** checked against the credentials you are logged in with, so make sure it matches.
  How to get it for each environment:

  | Environment | Value | How to find it |
  |---|---|---|
  | AWS | 12-digit account ID | `aws sts get-caller-identity --query Account --output text` |
  | Azure | Subscription GUID | `az account show --query id -o tsv` |
  | GCP | Project ID | `gcloud config get-value project` |
  | OCI | Tenancy OCID | `tenancy` line in `~/.oci/config`, or `oci iam tenancy get --tenancy-id <ocid>` |
  | vSphere | vCenter hostname | The FQDN you log in to (same as `VSPHERE_SERVER`) |
  | Nutanix | Prism cluster UUID | `ncli cluster info` on a CVM, or Prism → Settings → Cluster Details |
  | OpenShift | API server URL | `oc whoami --show-server` |
  | Proxmox | Cluster name | `pvecm status` (Cluster information → Name); for a standalone host use its node name |
  | KVM | Hypervisor host name | The host in your `libvirt_uri` |

- **`profile`** — Which catalog profile to deploy, as `{ "name": "...", "version": "..." }`.
  List the available profiles with `Get-ChildItem profiles/catalog` (each `<name>.yaml` is one profile).
  Open the file and copy its top-level `name:` and `version:` values; `description:`, `components:`, and `release_applicability:` tell you what it deploys and which releases it supports.
  Only `name` selects the file; `version` is not currently enforced, so check it matches yourself.
- **`release_family`** — `"23.1"` only. It must be listed in the profile's `release_applicability`.
  Director clusters allow at most 4 members and 1 arbiter.
- **`fips_mode`** — Optional, default `false`.
  Set `true` only if every Director, Analytics, and Concerto image is a FIPS build; see `images.*.fips` below.
- **`site_mapping`** — Maps each **logical site** defined in the profile's `sites:` list to a real location.
  Every site the profile lists must have an entry, or the plan fails with `BR-06`; extra entries are ignored.
  Both current catalog profiles define one site, `primary`, so you only need a `primary` entry.
  The "primary/secondary/arbiter" names in `prod-ha-single-site` are **cluster roles**, not sites: every node is placed in the `primary` site.
  Instance ids shorten those ranks to `pri`, `sec`, `ter`, `quad`, `quin`, and `arb` (for example `dir-pri-1`, `dir-sec-1`, `dir-arb-1`).
  A repeated member with no explicit rank takes the rank from its position, so the second Controller is `ctrl-sec-1` and the second Service VNF is `svnf-sec-1`.
  VMS nodes that share a personality stay `pri` and increment: `vms-worker-pri-1`, `vms-worker-pri-2`.
  On each subnet the arbiter is addressed after the other ranks of that component, so `dir-pri-1`, `dir-sec-1`, then `dir-arb-1`.
  The SASE Gateway has no rank: its id is `sase-1`.
  Future dual-site profiles will define a second logical site (for example `secondary`); you would then add a second key with the same shape and suffix that site's networks with `@secondary`.
  Keys you can set in each site entry:
  - `region` / `zone` — Clouds (AWS, Azure, GCP, OCI).
    `zone` is the availability zone (AWS `us-west-1a`, Azure `"1"`/`"2"`/`"3"` or `""` in regions without zones, OCI availability domain).
    On AWS the subnets and every node go into this one zone, and `region` must match the root's `aws_region`.
  - `datacenter` / `cluster` / `host` — On-prem (vSphere, Proxmox, KVM, Nutanix, OpenShift): which datacenter, cluster, and host to place nodes on.
  - `storage_domain` / `network_location` — Optional on-prem placement hints where the provider supports them.
- **`networks`** — One entry per network role and site, keyed `ROLE@site` (`MGMT@primary`, `CTRL@primary`, `WAN1@primary`, …), matching the profile's `networks:` list.
  `"ownership": "create"` makes a new subnet and needs a `cidr`.
  `"ownership": "use_existing"` attaches to one you already have and needs an `existing_ref` (subnet ID, VNet subnet resource ID, bridge name, …).
  `"public": true` gives the role public addressing; `gateway` is optional for on-prem providers.
- **`images`** — One entry per component type in the profile (`director`, `analytics`, `controller`, `concerto`, `vms`); a missing one fails the plan.
  Use **your** image references; the example IDs are lab-specific.
  Each entry has:
  - `identifier` (required) — What the provider boots from: AMI ID, Azure managed-image resource ID, Proxmox `file_id`, qcow2 path or URL, OVA path, and so on.
  - `format` (required) — The image type: `ami`, `vhd`, `qcow2`, `ova`, `ovf`, `iso`, or `image`.
    It must be one the provider supports (see the Image format column in step 1), otherwise the plan fails with `BR-10`.
  - `version` (required) — The Versa software version in the image (for example `23.1.2`, or `13.1.1` for Concerto).
    It is written into the manifest so Ansible can pick version-specific tasks and the default bootstrap password (Concerto 13.1+ differs); it is not cross-checked against `release_family`.
  - `build` (optional) — The full build name (for example `versa-director-49079fc-23.1.2-J`).
    Recorded in the manifest and report for traceability only.
  - `checksum` (optional) — The image checksum from Versa or your image-prep run.
    It is recorded for audit and not verified by OpenTofu; leaving it out adds an `AR-04` advisory to the report.
  - `fips` (optional) — Marks the image as a FIPS build.
    For Director, Analytics, and Concerto, the plan checks that each image's FIPS-ness matches `fips_mode` (`BR-05`); an image counts as FIPS if `fips` is `true` **or** its `identifier` contains "fips".
    Cloud IDs like AMIs never contain "fips", so set `"fips": true` explicitly on those.
    Controller and VMS images are not checked, but the value is still recorded in the manifest.
- **`public_exposure`** — Optional.
  `director_https_public` / `concerto_https_public` publish HTTPS 443 on a per-node public IP.
  SSH from the internet stays closed unless `ssh.public_enabled` is `true` **and** `ssh.admin_cidrs` lists at least one CIDR that is not `0.0.0.0/0` (`BR-09`).
- **`ansible_runner_cidrs`** — **Required in practice**: the plan fails if it is empty.
  These are the source IP ranges of the machine(s) that will run the Ansible project, written as CIDRs (`10.99.0.0/24` for a runner subnet, `203.0.113.10/32` for a single host).
  On cloud providers the root opens inbound SSH (TCP 22) from these ranges to the **Director** nodes only; the other nodes are reached through the Director over the internal headend network, and the manifest records this under `ansible_access`.
  Use the address the runner's traffic actually arrives from: its private range if it reaches the management network over VPN, peering, or from inside the VPC/VNet, or its public egress IP as a `/32` if it comes over the internet.
  This is separate from `public_exposure.ssh`, which is for human admins.
- **`tags`** — **Optional.**
  Key/value labels (for example `owner`, `cost-center`) applied to every resource that supports tags; omit it or use `{}` for none.

Each root also takes a few environment-specific variables (for example `aws_region`, `aws_profile`, `vpc_cidr` on AWS; `vnet_cidr`, `azure_resource_group_name` on Azure; `proxmox_endpoint`, `proxmox_node`, `proxmox_datastore` on Proxmox).
See the variable blocks at the top of `roots/<env>/main.tf` and the operator guide.

To reuse networks someone else owns, or to adopt existing objects into state, see `docs/operators/import-ownership.md`.

### 4. Plan

Sign in to your environment first (for example `aws sso login --profile X` then `$env:AWS_PROFILE = "X"`, or `az login`).
Then, from the root for your environment:

```powershell
cd roots/aws
tofu init
tofu validate
tofu plan "-var-file=../../deployments/hq-lab.tfvars.json" "-out=hq-lab.tfplan"
```

In PowerShell, keep the quotes around `-var-file=…` and `-out=…`.
Unquoted, PowerShell can split an argument that starts with `-` at a `.`, and `tofu` then fails with "Too many command line arguments".

For Proxmox, use the helper so the API password is prompted and never written to disk:

```powershell
.\scripts\proxmox-plan.ps1 init
.\scripts\proxmox-plan.ps1 plan -VarFile ..\..\deployments\hq-pve-lab.tfvars.json
```

If the configuration breaks a deployment rule, the plan stops with a coded error, for example `BR-09: Public SSH requires explicit admin_cidrs and forbids 0.0.0.0/0` or `BR-12: VMS node count must be 1 (lab) or ≥3 (HA)`.
Fix the tfvars and re-plan.
Non-blocking warnings (such as an image with no `checksum`) appear in the `advisories` output and in the report.

Optionally, run the V1 policy checks against the plan (requires Conftest, see `ci/README.md`).
They reject load balancers, bootstrap-password strings, and `0.0.0.0/0` SSH:

```powershell
cmd /c "tofu show -json hq-lab.tfplan > hq-lab.plan.json"
conftest test -p ../../ci/policy hq-lab.plan.json
```

The `cmd /c` wrapper matters on Windows PowerShell 5.1, whose `>` writes UTF-16 files that Conftest may fail to parse; in PowerShell 7 a plain `>` is fine.

Plan files can contain sensitive data; they are git-ignored, but delete them when you are done.

### 5. Apply

```powershell
tofu apply hq-lab.tfplan
```

(Proxmox: `.\scripts\proxmox-plan.ps1 apply -VarFile ...`.)

### 6. Hand off to Ansible

After apply, `out/<deployment_name>/` (at the repo root; override with the `output_dir` variable) contains:

| File | Use |
|---|---|
| `manifest.json` / `manifest.yaml` | Full description of every node: role, cluster membership, IPs per network, public endpoints, image, sizing. This is the Ansible input contract (`schemas/manifest.schema.json`) |
| `inventory.ini` | Ansible inventory with `ansible_user=admin`, grouped by role (`directors`, `directors_primary`, `analytics`, `controllers`, `concerto`, `vms`, …) and by site (`site_primary`) |
| `report.md` | Human-readable review: topology, placement, networks, public endpoints, security flows, protected resources, advisories |

Point the Ansible project at these files.
Ansible logs in as `admin` with the Versa default bootstrap password, which it supplies itself and rotates immediately (see `docs/security/bootstrap-credentials.md`).
Nothing in `out/` contains a password.

`out/` is git-ignored and can be regenerated from state at any time with another `tofu apply`.

### 7. Change, replace, or tear down

- **Change** (resize, add tags, open HTTPS): edit the tfvars, then plan and apply again.
- **Replace or destroy nodes:** Versa node VMs on AWS, Azure, and Proxmox are protected with `prevent_destroy`, so a plain `tofu destroy` or a replacing change will fail on purpose.
  Follow the break-glass procedure in `docs/lifecycle.md` (set `allow_node_replace` or `allow_deployment_destroy`, temporarily relax the protection, apply, then restore it).

### State

State is **local only** in V1: it lives in `roots/<env>/terraform.tfstate` and is git-ignored.
Back it up and protect it; losing it means OpenTofu no longer knows what it created.
Since the state file is per root, running a second deployment from the same root needs a separate local workspace (`tofu workspace new <deployment_name>`) so the two don't overwrite each other.
Watch for this in the plan: if it reports many objects "deleted outside of OpenTofu" (often because the region changed, so the provider can't see the old resources), stop — applying would silently drop the existing deployment from state and leave it running unmanaged.
Check `tofu workspace show` and `tofu state list` before planning a new deployment.

## Validate the repo (contributors)

Offline checks that CI runs; no cloud access needed:

```powershell
python tools/validate_schemas.py
python tools/validate_fixtures.py
```

CI pipelines and Conftest setup: `ci/README.md`.

## Layout

```
docs/                 # requirements, architecture, phases 06–08, operator guides
profiles/             # catalog (lab-single-site, prod-ha-single-site) + sizing + schema
schemas/              # I/O + module contracts (JSON Schema Draft 2020-12)
tools/                # validate_schemas.py, validate_fixtures.py
scripts/              # operator helpers (proxmox-plan.ps1)
modules/core/         # provider-neutral: resolve → validate → naming → manifest
modules/providers/*   # aws, azure, proxmox, kvm, gcp, oci, vsphere, nutanix, openshift
roots/*               # thin composition roots (one env type each) — run tofu here
examples/             # per-provider starting tfvars
tests/                # contract fixtures
ci/                   # pipelines + Conftest policy
.github/workflows/    # CI wrapping ci/pipelines
VERSIONS.md           # engine/provider pins (proven vs scaffold)
```

The module boundaries and the three-stage pipeline (resolve → provision → assemble) are in `docs/02-architecture-phase3.md` §3–§4.
Adding a new environment: `docs/adding-a-provider.md`.

## Further reading

- Implementation status and decisions: `docs/08-implementation-status.md`
- Interface/NIC layout per component: `docs/03-interface-layout.md`
- Lifecycle and break-glass: `docs/lifecycle.md`
- Bootstrap credentials: `docs/security/bootstrap-credentials.md`
- CI pipelines: `ci/README.md`

## Ground rules (summary — full list in `CLAUDE.md`)

- No Versa application configuration in Terraform (that is Ansible's job).
- Local state only in V1; **never commit** state, plan files, or secrets (see `.gitignore`).
- Bootstrap is password SSH as `admin` (see `docs/security/bootstrap-credentials.md`).
  Passwords never appear in code, state, outputs, or reports.
- Images are user-supplied references; no hardcoded IDs.
- Do not pin provider versions until compatibility testing (record in `VERSIONS.md`).
