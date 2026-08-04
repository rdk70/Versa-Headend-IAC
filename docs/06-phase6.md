# Phase 6 — ops hardening (CI, policy, lifecycle, air-gap)

**Status:** complete.

Phase 5 provider scaffolds are complete; live proof of every provider was **not**
required to finish Phase 6.

## Scope

| Item | Doc / path | Source |
|---|---|---|
| CI scripts | `ci/pipelines/` | Arch §12, Q‑D5 |
| Policy-as-code | `ci/policy/` | Q‑D5 |
| Lifecycle procedures | `docs/lifecycle.md` | Arch §13 |
| Air-gap mirrors | `docs/airgap.md` | Q‑D8 |
| Version pins | `VERSIONS.md` | Q‑D1 |
| Add-provider recipe | `docs/adding-a-provider.md` | Arch §5.3 |

## Definition of done (Phase 6)

- [x] `ci/pipelines/schema.sh` + fixture validators
- [x] `fmt-validate` script for all roots
- [x] Conftest policies + `ci/policy/testdata/` fixtures
- [x] `docs/lifecycle.md` + `docs/airgap.md`
- [x] `VERSIONS.md` lists proven applies (AWS, Proxmox, Azure) and scaffold-only others
- [x] GitHub Actions (`.github/workflows/ci.yml`) wrapping the same scripts
- [x] Fixture schema fixes (OCI failure-domain enums; input `gateway`)
- [ ] Operator review of lifecycle/air-gap docs (ongoing human process)
- [x] `fmt-validate` green in CI once lockfiles / provider mirrors are settled

## Non-goals

- Proving GCP/OCI/KVM/vSphere/Nutanix/OpenShift applies
- Remote state, LBs, Versa application configuration

**Next:** Phase 7 — `docs/07-phase7.md` (mostly complete). Project decision log — `docs/08-implementation-status.md`.
