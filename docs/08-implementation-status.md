# Implementation status and project decisions

Living record of **what was built** after the Phase 3 architecture doc. The
requirements spec (`docs/01-requirements-rev2.md`) and architecture proposal
(`docs/02-architecture-phase3.md`) remain authoritative for *design*; this doc
tracks *delivery* and ratified execution choices.

---

## Phase summary

| Phase | Scope | Status |
|---|---|---|
| 4 | AWS `lab-single-site` end-to-end | **Complete** — live apply |
| 5 | All 9 DR-6 environment types | **Complete (scaffold)** — modules, roots, examples, operator docs, contract fixtures |
| 5 (proof) | Live apply per provider | **Partial** — AWS, Proxmox, Azure proven; KVM/GCP/OCI/vSphere/Nutanix/OpenShift remain scaffold until labs exist |
| 6 | CI, policy, lifecycle docs, air-gap | **Complete** → `docs/06-phase6.md` |
| 7 | V1 completeness (not in brief §39) | **Complete** → `docs/07-phase7.md` |
| **V1** | Release tag `v1.0.0` | **Released** — schemas at 1.0 (additive-only per `schemas/CHANGELOG.md`); proven applies AWS, Proxmox, Azure; local state; per-node `direct_ip` publish |

**Decision (owner):** Finishing Phases 6–7 does **not** require proving every Phase 5
scaffold with a live apply. Scaffolds stay in tree for when labs are available.

---

## Proven lab deployments (handoff)

| Provider | Example / notes | Handoff path (typical) |
|---|---|---|
| AWS | `examples/aws-lab-single-site/` | `out/<deployment_name>/` |
| Proxmox | `examples/proxmox-lab-single-site/` | e.g. `out/hq-pve-lab/` |
| Azure | `examples/azure-lab-single-site/` | e.g. `out/hq-azure-lab2/` |

Credentials and images are always operator-supplied; never commit state or secrets.

---

## Catalog and core decisions

| Topic | Decision |
|---|---|
| `lab-single-site` | Profile **v1.1.0** includes **VMS** (1 node for lab per DR-15). HA VMS still requires ≥3 nodes in other profiles. |
| `prod-ha-single-site` | Added in Phase 7: single-site HA footprint (Director pair, analytics+search, 2× controller, Concerto pair, 3× VMS). Dual-site catalog entries remain **future**. |
| Node IDs | Topology resolver: standalone lab keeps `dir-primary-1` style; HA uses `dir-primary-1` / `dir-secondary-1` (and `ana-analytics-…` / `ana-search-…`) so peers do not collide. |
| Input `gateway` | Optional on `networks.*` in `input.schema.json` (on-prem/hypervisor); also on `resolved`. |
| OCI capabilities | `availability_domain` and `fault_domain` allowed in `capabilities.schema.json` placement enums. |
| Concerto disk (sizing) | `profiles/sizing/250-cpe.json` Concerto root disk bumped to **256 GB** after Azure lab image size. |
| Azure SKUs | Lab map uses **Standard_D*s_v3** (not v5) where DSv5 quota was zero. |
| Azure provider | `prevent_deletion_if_contains_resources = false` on the provider block in `roots/azure` (RG delete / recreate hygiene). |

---

## Lifecycle (Q-D6 partial)

| Item | Status |
|---|---|
| Root flags `allow_node_replace`, `allow_deployment_destroy` | Exposed on all roots (default `false`) — **operator intent** / documentation |
| `prevent_destroy` on Versa node VMs | **`true` literal** on **AWS, Azure, Proxmox** compute (proven providers) |
| OpenTofu limitation | `prevent_destroy` cannot reference variables; break-glass = temporarily set literal `false` in compute module — see `docs/lifecycle.md` |
| Report `managed_resources.prevent_destroy` | **`true`** in manifest report (no longer `stub`) |
| Provider snapshot automation | **Still deferred** |
| `prevent_destroy` on scaffold-only providers | **Not yet wired** — same pattern as proven providers when those roots are hardened |

---

## Handoff artifacts (Q-D4)

| Artifact | Status |
|---|---|
| `manifest.json` | Emitted |
| `inventory.ini` | Emitted |
| `report.md` | Emitted |
| `manifest.yaml` | **Emitted** (Phase 7) — same content as JSON |

---

## Import / ownership (Q-D2 partial)

| Item | Status |
|---|---|
| `create` / `use_existing` | First-class in input + providers |
| `import` in schema | Reserved; manual `tofu import` only |
| Automated bulk discovery | **Still deferred** |
| Operator doc | `docs/operators/import-ownership.md` |

---

## CI and policy (Q-D5)

| Item | Path |
|---|---|
| Schema + fixtures | `ci/pipelines/schema.sh`, `tools/validate_*.py` |
| fmt + validate roots | `ci/pipelines/fmt-validate.sh` |
| Conftest on plan JSON | `ci/policy/`, `ci/pipelines/policy.sh` |
| GitHub Actions | `.github/workflows/ci.yml` |
| Conftest install | `ci/README.md` (not vendored in repo) |

Policies (V1): no load balancers in plan, no bootstrap password strings in plan attrs,
no `0.0.0.0/0` SSH on AWS SG rules; HCL check forbids `terraform.backend` blocks.

**Still open:** `fmt-validate` reliably green in CI after lockfiles/mirrors; `tofu test` /
plan-on-examples in CI (architecture §12 aspirational list).

---

## Air-gap (Q-D8)

Delivered: `docs/airgap.md` (mirror checklist). Operator review is ongoing.

---

## Still deferred (unchanged intent)

- **Q-D3** — Analytics aggregator / multi-cluster topologies (beyond single-site HA profile)
- **Q-D6** — Automated provider snapshots
- **Q-D9** — Full inter-site connectivity depth per provider
- **Q-D10** — Remote / encrypted / locked state (DR-11 local-only V1)
- **DR-10** — Load balancers, WAF, DDoS for public HTTPS
- **Versa application config** — Ansible only
- **Example tfvars** for `prod-ha-single-site` on AWS (optional Phase 7 follow-up)

---

## Azure lab operational notes

Recorded from `hq-azure-lab2` style runs (see also `docs/operators/azure.md`):

- Managed images are **regional** — `site_mapping.primary.region` must match image location.
- **West US** has no availability zones in some subscriptions — `zone` may be `""`.
- VNet delete can fail while **Bastion** (or other orphans) still references the VNet; remove dependents or use `az group delete` and wait before recreate with the same name.
- After RG delete: `az group wait --deleted` before re-apply; avoid stale state pointing at deleted IDs.
- VHD gallery copy: prefer blob copy + `az image create` when `az image copy` fails on unmanaged sources.

---

## KVM operational notes

- Remote **`qemu+ssh://` only** (no local `qemu:///system` in V1 root).
- Image `identifier`: runner path (upload), HTTP URL, or **bare pool volume name** — not a path that exists only on the remote host without upload.

---

## Proxmox operational notes

- Bridges must **pre-exist** (`use_existing`); lab uses imported qcow2 `file_id` on datastore.
- Guest agent optional; inventory may use planned vs observed mgmt IP (see operator guide).
