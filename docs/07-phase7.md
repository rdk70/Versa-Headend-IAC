# Phase 7 — V1 completeness

**Status:** mostly complete. Phase 6 (CI / policy / lifecycle docs / air-gap) is **complete**.
See also `docs/08-implementation-status.md` for the consolidated decision log.

Phase 7 is **not** named in the original brief §39. It closes remaining V1
architecture stubs and deferred items that stay inside V1 constraints (local
state, no LBs, no Versa app config, no remote state).

## Scope

| Item | Source | Deliverable |
|---|---|---|
| Lifecycle enforcement | Arch §13, Q‑D6 | Wire `prevent_destroy` on Versa nodes (proven providers); honest flag procedure in `docs/lifecycle.md`; report no longer says `stub` |
| YAML manifest | Arch §14.4, Q‑D4 | Emit `manifest.yaml` alongside `manifest.json` |
| HA catalog profile | DR‑1/15/16, arch examples | `profiles/catalog/prod-ha-single-site.yaml` + fixture validation |
| Import ownership | Q‑D2 | `docs/operators/import-ownership.md` (manual import; `create`/`use_existing` remain primary) |
| Status hygiene | — | `CLAUDE.md` / `README.md` / Phase 6 marked done |

## Non-goals (still deferred)

| Item | Why |
|---|---|
| Prove every Phase 5 scaffold apply | Labs not required for V1 close |
| Remote state (Q‑D10) | Future version (DR‑11) |
| Load balancers / public publish beyond `direct_ip` | DR‑10 |
| Analytics aggregator / multi-cluster (Q‑D3) | Later |
| Provider snapshot automation (Q‑D6 remainder) | Later |
| Versa application configuration | Ansible only |

## Definition of done

- [x] Proven providers (AWS, Azure, Proxmox): node VMs have `prevent_destroy = true`
- [x] `docs/lifecycle.md` documents TF literal limitation + break-glass replace/destroy
- [x] Manifest report lists `prevent_destroy: true` (not stub)
- [x] `manifest.yaml` written by `modules/core/manifest`
- [x] `prod-ha-single-site` profile in catalog + fixture validator coverage
- [x] Import ownership doc published
- [x] `CLAUDE.md` / `README.md` reflect Phase 7
- [x] Fixture validators green locally (`python tools/validate_fixtures.py`)
- [x] Optional: example tfvars for `prod-ha-single-site` on AWS

## Order of work

1. ~~Lifecycle + report truthfulness~~
2. ~~YAML manifest~~
3. ~~HA profile + import doc~~
4. ~~README / CLAUDE wrap~~
5. Confirm validators; optional AWS HA example

## References

- Lifecycle procedure: `docs/lifecycle.md`
- Import modes: `docs/operators/import-ownership.md`
- HA profile: `profiles/catalog/prod-ha-single-site.yaml`
- Manifest module: `modules/core/manifest/` (`manifest.yaml` + JSON)
