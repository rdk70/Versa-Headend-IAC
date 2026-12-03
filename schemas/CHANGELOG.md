# Schema changelog

Contract schemas under `schemas/` and `profiles/schema/` follow semantic intent:
**additive-optional changes only** within `schema_version` **1.x**. Downstream
Ansible pins against `manifest.schema.json` (`schema_version` field in emitted
`manifest.json` / `manifest.yaml`).

## 1.0 — initial contracts (Phase 3)

Baseline JSON Schema (Draft 2020-12) for:

- `input.schema.json` — root tfvars / deployment inputs
- `resolved.schema.json` — core → provider handoff
- `provisioned.schema.json` — provider → manifest handoff
- `capabilities.schema.json` — per-environment provider descriptor
- `manifest.schema.json` — Ansible handoff (non-secret)
- `image-ref.schema.json` — image prep cross-reference
- `profile.schema.json` — catalog / custom profiles

## Post-1.0 additive changes (still 1.x)

| Change | Files | Notes |
|---|---|---|
| Optional per-network `gateway` on input | `input.schema.json` | On-prem / hypervisor examples (e.g. Nutanix lab); mirrors optional `gateway` on `resolved` |
| OCI placement failure domains | `capabilities.schema.json` | Added `availability_domain`, `fault_domain` to `placement.failure_domain_types` enum (OCI-native) |
| 1.2: `interfaces[].secondary_ips` | `manifest.schema.json` | Reserved, purpose-tagged addresses. First use is `vms_elastic`. Optional, so 1.0 and 1.1 manifests remain valid. |

No breaking renames or required-field additions without a future **2.0** bump and
Ansible manifest pin update. `manifest.schema_version` may move within **1.x** when a new optional field is emitted.

## Compatibility rule

Within **1.x**:

- New object properties must be **optional** or have defaults.
- Enums may **grow** (new allowed values); existing values are not removed.

Record any future schema edits in this file before merge.
