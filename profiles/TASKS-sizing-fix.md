# TASKS-sizing-fix.md — consolidate the sizing catalog

> Paste into the repo root. Tell the agent: "Read CLAUDE.md, then execute
> TASKS-sizing-fix.md task by task, in order. One commit per task. Show me the
> acceptance-check output after each task before moving to the next."

## Context (for the agent)

`profiles/sizing/tiers.yaml` has just been replaced with a corrected, consolidated version
(already done — see `profiles/sizing/tiers.yaml` in the working tree). It supersedes
`profiles/sizing/250-cpe.json`, which had drifted from it (11 field mismatches found by
diffing the two files for the same tier — wrong AWS instance types, missing
`hub_controller` entry, inconsistent cpu/memory pairings). The new file also adds
`director_arbiter` and `concerto_arbiter` entries that were missing from both old files,
and covers 4 tiers (`250-cpe`, `500-cpe`, `1000-cpe`, `2500-cpe`) — the remaining 4 official
tiers (3500/5000/10000/20000 CPE) are intentionally not yet included (blocked on a pending
decision, DR-18, unrelated to this cleanup).

Do not re-derive or second-guess the numbers in the new `tiers.yaml` — treat it as
authoritative input for this task. Do not touch `profiles/catalog/*.yaml` — they already
reference `sizing_ref: 250-cpe` and that key still resolves correctly in the new file.

## TASK 1 — Remove the superseded per-tier file

1. Search the repo for any reference to `250-cpe.json`, `500-cpe.json`, or a generic pattern
   like `*-cpe.json` (in code, docs, CI scripts, anywhere) — not just the file itself.
2. If nothing outside `profiles/sizing/250-cpe.json` references it, delete the file.
3. If something DOES reference it (e.g., a resolver hardcoded to read a JSON file per tier),
   stop this task and report what you found — do not delete yet. That reference is Task 2's
   job to fix first.

**Acceptance:** `git grep -n "cpe.json"` (or equivalent) returns nothing, and the file no
longer exists, OR you've reported a blocking reference instead of deleting.

## TASK 2 — Update any code that reads the old sizing format

1. Find wherever sizing data is actually loaded (likely somewhere under `modules/core`,
   possibly a Python/Terraform data source referenced by `tools/`). Search for
   `sizing_ref`, `profiles/sizing`, or similar.
2. If it currently expects one JSON file per tier, change it to load the single
   `profiles/sizing/tiers.yaml`, parse it as a mapping keyed by tier id (e.g. `"250-cpe"`),
   and look up `components.<component_type>` from there.
3. If it already reads a YAML/mapping-style file generically, this may need no change —
   just confirm and report that.

**Acceptance:** a lookup of `sizing_ref: 250-cpe` for `component_type: director` resolves to
`cpu: 16, memory_gb: 32, aws_instance_type: c5.4xlarge` (from the new file) through whatever
mechanism the codebase actually uses (test/validator run, not just code reading).

## TASK 3 — Rewrite `profiles/sizing/README.md`

Replace its content entirely with:

```markdown
# Sizing reference (S-02 tiers)

Single consolidated file: `tiers.yaml`, keyed by `sizing_ref` (e.g. `250-cpe`) as used in
profile catalog components (`profiles/catalog/*.yaml`).

Supersedes the earlier per-tier `profiles/sizing/<tier>.json` file, which has been removed —
having two sizing sources for the same tier led to real, undetected drift (see project history).
`tiers.yaml` is now the single source of truth.

Sourcing: numbers are drawn from Versa's official Hardware and Software Requirements for
Headend page where available (Director/Director-arbiter/Analytics/Controller: AWS-specific
table; Concerto/Concerto-arbiter: bare-metal table, since Versa gives no AWS-instance guidance
for Concerto). Service VNF and VMS are NOT sized by Versa's headend guide at all — those
entries are placeholders, marked as such in each component's `notes` field.

Two entries are intentionally left `aws_instance_type: null` (hub_controller at 1000/2500 CPE;
director at 2500 CPE) because Versa's own documentation doesn't map cleanly onto a real AWS
instance size at those points. Do not fill these in without an explicit decision — see
`docs/08-implementation-status.md` for the open-item record.

Only 4 of the 8 official CPE tiers (250/500/1000/2500) are populated. The remaining tiers
(3500/5000/10000/20000) require a Director/Analytics per-cluster sizing model (proposed as
DR-18) before they can be represented — see `docs/01-requirements-rev2.md`.
```

**Acceptance:** file content matches exactly.

## TASK 4 — Re-validate everything

Run:
```
python tools/validate_schemas.py
python tools/validate_fixtures.py
```
Fix anything that breaks as a *result of this change* (e.g., a fixture that hardcoded the old
wrong numbers). Do not fix unrelated pre-existing failures — report them separately instead.

**Acceptance:** both commands exit 0, or you've listed exactly which failures are unrelated
to this change and why.

## TASK 5 — Record the two open sizing decisions

Add a short entry to `docs/08-implementation-status.md` (under whatever section holds open
items) stating, without resolving either:

- **hub_controller AWS instance type is unresolved at the 1000 CPE and 2500 CPE tiers.**
  Controller's base vCPU count + Versa's required 8 dedicated control-plane cores lands on a
  vCPU total with no matching AWS instance size. No profile should set
  `component_type: hub_controller` at those tiers until this is decided.
- **director AWS instance type at the 2500 CPE tier is contested between two Versa sources**
  (generic AWS table: `c5.4xlarge`; 23.1.1+-specific table: 24 vCPU/64GB, no exact SKU).
  Left `null` in `tiers.yaml` pending a decision.

**Acceptance:** entry exists; no attempt to resolve either item.

## TASK 6 — Write the DR-18 proposal into the repo, then reference it from CLAUDE.md

**Context:** DR-18 is a proposal from a chat session with the project owner's AI assistant —
it has **never been written into this repo before**. It does not exist anywhere else. Do not
skip or abbreviate this step assuming the content exists elsewhere; write it in full, verbatim.

1. Open `docs/01-requirements-rev2.md`. If a `## Proposed decisions (pending ratification)`
   section does not already exist, create one near the ratified decision register. Add the
   following entry exactly as written:

   ```markdown
   ### DR-18 (PROPOSED — not yet ratified)

   **Problem:** DR-1 (Director cap) and DR-16 (Analytics cap) were written as deployment-wide
   ceilings. Versa's official sizing guidance for CPE tiers 3500 and above uses REPEATABLE
   CLUSTERS (e.g., 2/3/6 independent Director pairs and 2/4/8 Analytics clusters at
   5K/10K/20K CPE respectively) rather than one larger cluster. As worded, DR-1/DR-16 cannot
   represent Versa's own official sizing for tiers 3500 CPE and above.

   **Tier-by-tier finding** (source: Versa "Hardware and Software Requirements for Headend",
   fetched 2026-07-21):

   | Tier | Director | Analytics | Fits DR-1/DR-16 as currently worded? |
   |---|---|---|---|
   | 250/500/1000 CPE | 1 cluster (1P+1S+1A) | 1 cluster (2A+2S) | Yes |
   | 2500 CPE | 1 cluster (1P+1S+1A) | 1 cluster (4A+2S) — exactly the DR-16 max | Yes, at the ceiling |
   | 3500 CPE | 1 cluster (unchanged) | 2 clusters (4A+2S + 2A+2S = 10) + Aggregator | No — Analytics breaks the cap |
   | 5000 CPE | 2 pairs (4 nodes) | 2 clusters (12 nodes) + Aggregator | No — both break |
   | 10000 CPE | 3 pairs (6 nodes) | 4 clusters (24 nodes) + Aggregator | No — both break |
   | 20000 CPE | 6 pairs (12 nodes) | 8 clusters (48 nodes) + Aggregator | No — both break |

   Log-forwarder cap (≤8/region) holds at every tier ≥2500 CPE — unaffected by this proposal.

   **Proposed amendment:** The Director cap (DR-1) and the Analytics cap (DR-16) apply
   **per cluster**, not per deployment. A profile may declare multiple clusters of the same
   `component_type` via distinct `cluster_id`s to represent Versa's documented multi-cluster
   scaling. Any deployment with 2+ Analytics clusters must include an Analytics Aggregator
   (`analytics_personality: aggregator`). Requires updating BR-01/BR-03 in
   `modules/core/validation` to check limits per `cluster_id` group instead of
   deployment-wide. No schema change is needed — `cluster_id`, `cluster_role`, and
   `analytics_personality: aggregator` already exist in `profile.schema.json` /
   `resolved.schema.json`.

   **Status:** awaiting owner decision. Does not block tiers 250/500/1000/2500 (already
   clean under current rules) or this sizing-catalog fix.
   ```

2. In `CLAUDE.md`'s status section, add exactly this line (do not paraphrase):

   `- **DR-18 (proposed, unratified):** Director/Analytics per-cluster sizing model needed for 3500+/5000+/10000+/20000 CPE tiers — full proposal in docs/01-requirements-rev2.md under "Proposed decisions (pending ratification)". Awaiting owner decision; does not block the 4 clean tiers (250/500/1000/2500).`

**Acceptance:** `docs/01-requirements-rev2.md` contains the DR-18 proposal text verbatim
under a section clearly marked pending/unratified (not mixed into the ratified register);
`CLAUDE.md` contains the exact line above; neither file states DR-18 as decided or in effect.

## Final report

List: files changed per task, the two validator outputs, and the grep result from Task 1
proving no dangling references to the old per-tier JSON file remain.
