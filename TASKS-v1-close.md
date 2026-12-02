# TASKS-v1-close.md — precise instructions for the AI agent

> Paste this file into the repo root and tell the agent: "Execute TASKS-v1-close.md task by task,
> in order. One commit per task. Do not start the next task until the current task's acceptance
> checks pass. Do not modify anything outside the files each task names."

## Ground rules for this work (repeat back before starting)

- Read `CLAUDE.md` first. All its rules apply.
- **Do NOT** modify `modules/core`, any `schemas/*.json`, or `profiles/schema/*.json` except where a
  task explicitly says so.
- **Do NOT** add remote state, load balancers, or any Versa application configuration.
- **Do NOT** touch `terraform.tfstate*`, `out/`, or anything git-ignored.
- One commit per task, message format: `docs: <task-id> <summary>` or `test: ...` / `ci: ...`.
- After every task, run: `python tools/validate_schemas.py && python tools/validate_fixtures.py`
  and report the output.

---

## TASK 1 — Replace the stale interface-layout doc (HIGHEST PRIORITY)

**Problem:** `docs/03-interface-layout.md` is the pre-ratification *capture template*. It shows the
ordinary Controller with `vni-0/0`=WAN1 and `vni-0/1`=CTRL❓ — the **opposite** of the ratified
layout (DR-7) — and Service VNF as placeholders. Interface order is blocking validation BR-04; a
future agent reading this file could regress it.

**Action:** Overwrite `docs/03-interface-layout.md` entirely with the ratified content below.
Do not merge with the old file; replace it.

```markdown
# VOS & headend interface layouts (RATIFIED — DR-7 / DR-12 / DR-14)

> Authoritative interface layouts. Ratified in Phase 2 (decision register DR-7, DR-12, DR-14 in
> `01-requirements-rev2.md`). Interface **Pos order is a blocking validation (BR-04)**.
> Layout is selected by **application role**, not by image — Controller, Hub Controller, and
> Service VNF share one VOS image but differ in vni→role mapping.
> Layouts are for release 23.1. Release 22.1 is out of scope.
> This file supersedes the pre-ratification capture template previously stored here.

## VOS roles

### Ordinary Controller (3 NICs)
| Pos | Interface | VOS idx | Role | Exposure | Notes |
|---|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private        | SSH 22, NETCONF 2022, REST 8443 from Director |
| 1 | `vni-0/0` | 0/0 | CTRL | Private        | control to Director/Analytics/headend |
| 2 | `vni-0/1` | 0/1 | WAN1 | Public-capable | VXLAN 4790, IKE 500/4500, ESP, cert 8080 |

### Hub Controller — 3-interface layout
| Pos | Interface | VOS idx | Role | Exposure | Notes |
|---|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private        | management |
| 1 | `vni-0/0` | 0/0 | WAN1 | Public-capable | WAN 1 |
| 2 | `vni-0/1` | 0/1 | LAN1 | Private        | ≥1 LAN required |

### Hub Controller — 4-interface layout
| Pos | Interface | VOS idx | Role | Exposure | Notes |
|---|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private        | management |
| 1 | `vni-0/0` | 0/0 | WAN1 | Public-capable | WAN 1 |
| 2 | `vni-0/1` | 0/1 | WAN2 | Public-capable | WAN 2 (4-IF layout only) |
| 3 | `vni-0/2` | 0/2 | LAN1 | Private        | required when vni-0/1 = WAN2 |

**Hub rule set:** `eth0`=MGMT always; `vni-0/0`=WAN1 always; `vni-0/1`=WAN2 **or** LAN1;
`vni-0/2` present **only** when `vni-0/1`=WAN2; ≥1 LAN required; 1–2 WAN allowed.

### Service VNF (3 NICs — same ordering as ordinary Controller; no LAN, per DR-14)
| Pos | Interface | VOS idx | Role | Exposure |
|---|---|---|---|---|
| 0 | `eth0`    | —   | MGMT | Private |
| 1 | `vni-0/0` | 0/0 | CTRL | Private |
| 2 | `vni-0/1` | 0/1 | WAN1 | Public-capable |

## Non-VOS roles (from Versa docs; see requirements rev2 §12)

### Director
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | `eth0` | MGMT | 443 public-capable; SSH private |
| 1 | `eth1` | CTRL | Private |
| 2 | `eth2` | DMZ  | Optional hardening for internet-facing Director; **not default** in V1 |

### Analytics
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | `eth0` | MGMT      | 443/8443 public-capable; SSH private |
| 1 | `eth1` | CTRL/REPL | Private (cluster + replication + log ingest) |

### Concerto
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | nic1 | MGMT | 443 public-capable; SSH private |
| 1 | nic2 | CTRL | Private (cluster) |

### VMS (1 node lab / ≥3 HA, per DR-15)
| Pos | Interface | Role | Exposure |
|---|---|---|---|
| 0 | mgmt       | MGMT         | 8091 from Director/Concerto; K8s control |
| 1 | traffic    | WAN1/ingress | 443/1813 public-capable |
| 2 | southbound | CTRL         | Private (MessageServer 1376/3101/3102) |
```

**Acceptance:** file contains no `❓`, no checkboxes, no "please confirm" language; Controller
row 1 is `vni-0/0` = CTRL; Hub row 1 is `vni-0/0` = WAN1.

---

## TASK 2 — Add DR-17 (Concerto 13.1+ bootstrap password) to the requirements spec

**Problem:** `CLAUDE.md` documents that Concerto **13.1+** uses default password
`Versa@N3twork5sjc` instead of `versa123`. This amends ratified DR-8, but
`docs/01-requirements-rev2.md` still states uniform `admin`/`versa123` — spec and delivery
disagree on a security-relevant fact.

**Action:** In `docs/01-requirements-rev2.md`, append this row to the **Ratified decision
register** table (after DR-16):

```
| **DR‑17** 🟢 | Bootstrap exception (amends DR‑8) | Discovered during delivery: **Concerto 13.1+** default is `admin` / `Versa@N3twork5sjc` (not `versa123`). Director/Analytics/VOS/VMS and Concerto < 13.1 remain `admin`/`versa123`. All DR‑8 handling rules unchanged: passwords never in code/state/outputs/inventory/reports; supplied to Ansible out‑of‑band; rotated immediately. Detail: `docs/security/bootstrap-credentials.md`. |
```

Then locate the DR-8 row in the same table and append to its cell:
`(Amended by DR‑17 for Concerto 13.1+.)`

If `docs/security/bootstrap-credentials.md` does **not** exist, create it with a short table of
component → default credential → source-of-truth note, containing **no other secrets**.

**Acceptance:** grep for `DR‑17` (and `DR-17`) finds the register row; DR-8 row references the
amendment; the referenced security doc exists.

---

## TASK 3 — Record the DR-6 ordering deviation as a formal amendment

**Problem:** DR-6 priority is AWS → KVM → Proxmox → vSphere → Azure → …, but live proof happened
AWS, Proxmox, **Azure** (lab availability). Recorded informally in `08-implementation-status.md`;
the spec should not read as self-contradictory.

**Action:** In `docs/01-requirements-rev2.md`, append to the DR-6 register cell:
`(Amendment: proof-of-apply may deviate from this order when a lab is unavailable; scaffolds are
still built in DR‑6 order. Live-proven so far: AWS, Proxmox, Azure — see
docs/08-implementation-status.md.)`

**Acceptance:** DR-6 cell contains the amendment; no other DR rows changed.

---

## TASK 4 — Add interface-order regression fixtures (BR-04)

**Problem:** the ratified vni→role ordering is enforced at runtime but has no dedicated
regression fixtures; the doc that could silently regress it was TASK 1's file.

**Action:** Extend the existing fixture/validator arrangement (follow the current pattern in
`tests/` and `tools/validate_fixtures.py` — do not invent a new framework) with assertions that:

1. A `resolved` fixture node with `component_type: controller` has interfaces exactly
   `[pos0 eth0/MGMT, pos1 vni-0/0/CTRL, pos2 vni-0/1/WAN1]` → **valid**.
2. A controller fixture with `vni-0/0` = WAN1 (swapped) → **rejected** by the validator/rule layer.
3. A `hub_controller` (four_if) fixture with
   `[eth0/MGMT, vni-0/0/WAN1, vni-0/1/WAN2, vni-0/2/LAN1]` → **valid**.
4. A hub fixture with `vni-0/2` present while `vni-0/1` = LAN1 → **rejected**.
5. A `service_vnf` fixture with any LAN-role interface → **rejected** (DR-14).

If the current rule layer cannot yet express one of the negative cases, implement the check where
BR-04 already lives (core validation), **not** in the JSON Schemas, and say so in the commit message.

**Acceptance:** `python tools/validate_fixtures.py` passes and its output shows the new
positive/negative cases; the negative cases demonstrably fail when their fixtures are marked as
expected-valid (spot-check one).

---

## TASK 5 — Make both validators green locally

**Action:** Run:

```
python tools/validate_schemas.py
python tools/validate_fixtures.py
```

Fix any failures. Constraints: schema files may only change if a fixture is *correct* and the
schema is *wrong* — justify in the commit message and record the change in TASK 7's CHANGELOG.
Otherwise fix the fixture. Then check the corresponding boxes in `docs/07-phase7.md`
("Fixture validators green locally") — and only those boxes.

**Acceptance:** both commands exit 0; `07-phase7.md` checkbox updated.

---

## TASK 6 — Commit lockfiles for proven roots; get `fmt-validate` green in CI

**Problem:** Phase 6 open item — "`fmt-validate` green in CI once lockfiles / provider mirrors
are settled."

**Action:**
1. For the **proven** roots only (`roots/aws`, `roots/azure`, `roots/proxmox`): run `tofu init`
   (or `tofu providers lock` for the platforms CI uses), commit the resulting
   `.terraform.lock.hcl` files. Never commit `.terraform/` directories or state.
2. Record the exact provider versions from those lockfiles in `VERSIONS.md` under the proven
   providers.
3. Edit `ci/pipelines/fmt-validate.sh` so scaffold-only roots (kvm, vsphere, gcp, oci, nutanix,
   openshift) are **fmt-checked but not `tofu validate`d** (validate requires init/plugins), OR are
   validated only when a mirror is configured — pick whichever matches the script's current
   structure, and comment why.
4. Run the script locally; then confirm `.github/workflows/ci.yml` invokes it and would pass.
5. Check the Phase 6 box in `docs/06-phase6.md`.

**Acceptance:** `ci/pipelines/fmt-validate.sh` exits 0 locally; lockfiles present for exactly the
three proven roots; `VERSIONS.md` updated; `06-phase6.md` box checked.

---

## TASK 7 — Schema changelog

**Action:** Create `schemas/CHANGELOG.md` documenting, from git history and
`docs/08-implementation-status.md`:
- `1.0` — initial contracts (Phase 3).
- Post-1.0 additions: optional per-network `gateway` on input + resolved; OCI
  `availability_domain` / `fault_domain` in capabilities placement enums; plus anything TASK 5
  legitimately changed.
State the compatibility rule: additive-optional changes only within schema_version 1.x; the
`manifest` schema is the contract downstream Ansible pins against.

**Acceptance:** file exists, lists the above, and states the 1.x additive-only rule.

---

## TASK 8 — Azure operator-doc note (provider deletion guard trade-off)

**Action:** In `docs/operators/azure.md`, add a short note: the Azure provider block in
`roots/azure` sets `prevent_deletion_if_contains_resources = false` for resource-group
delete/recreate hygiene; node protection relies on VM-level `prevent_destroy = true` instead;
operators should be aware RG-level deletion protection is intentionally relaxed.

**Acceptance:** note present; no code changes.

---

## TASK 9 — Optional but recommended: AWS HA example (plan-only)

**Action:** Create `examples/aws-prod-ha-single-site/terraform.tfvars.json` valid against
`schemas/input.schema.json`, using profile `prod-ha-single-site`, placeholder-but-plausible image
IDs, **no secrets**, and a README stating it is plan-exercised, not applied. If a fixture-level
validation of example tfvars exists, include this file in it. Then check the optional box in
`docs/07-phase7.md`.

**Acceptance:** the example validates against the input schema; running a plan is NOT required.

---

## TASK 10 — Close V1

**Action (only after Tasks 1–8 are done and validators are green):**
1. Update `CLAUDE.md`: Phase 7 → **COMPLETE**; "Immediate task" → maintenance + Ansible companion
   project; add one line: "Interface layouts: `docs/03-interface-layout.md` is ratified content
   (DR-7/12/14) — treat as authoritative alongside requirements §12."
2. Update `docs/08-implementation-status.md` phase table accordingly.
3. Tag: `git tag -a v1.0.0 -m "V1: schemas frozen at 1.0 (additive-only); proven providers AWS/Azure/Proxmox; local state; direct_ip publish"`.

**Acceptance:** tag exists; `CLAUDE.md` and `08` consistent with it.

---

## Final report

When done, output: per-task commit SHAs, the two validator outputs, the `fmt-validate` output,
and an explicit list of any file you changed that no task named (should be empty).
