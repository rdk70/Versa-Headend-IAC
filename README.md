# Versa Networks Headend — Infrastructure as Code

OpenTofu-primary (Terraform-compatible) IaC that **provisions** configurable Versa Networks headend
infrastructure and performs only minimal bootstrap. A **separate Ansible project** performs all Versa
application configuration.

> **AI agents:** start with [`CLAUDE.md`](./CLAUDE.md) — it has the current status, the non-negotiable
> rules, and the immediate task.

## Status

| Phase | Scope | State |
|---|---|---|
| 1 & 2 | Research + ratified requirements | ✅ Complete → `docs/01-requirements-rev2.md` |
| 3 | Architecture + schemas | ✅ Complete → `docs/02-architecture-phase3.md`, `schemas/` |
| 4 | First end-to-end path (AWS `lab-single-site`) | ✅ Complete — applied in lab |
| 5 | Provider expansion (all 9 DR-6 envs) | ✅ Scaffold complete — live: AWS, Proxmox, Azure |
| 6 | Hardening, CI, policy, air-gap | ✅ Complete → `docs/06-phase6.md` |
| 7 | V1 completeness (lifecycle, YAML, HA profile) | ✅ Mostly complete → `docs/07-phase7.md` |

## Layout

```
docs/                 # requirements, architecture, phases 06–08, operator guides
profiles/             # catalog (lab-single-site, prod-ha-single-site) + sizing + schema
schemas/              # I/O + module contracts (JSON Schema Draft 2020-12)
tools/                # validate_schemas.py, validate_fixtures.py
modules/core/         # provider-neutral: resolve → validate → naming → manifest
modules/providers/*   # aws, azure, proxmox, kvm, gcp, oci, vsphere, nutanix, openshift
roots/*               # thin composition roots (one env type each)
examples/             # per-provider lab-single-site tfvars
tests/                # contract fixtures
ci/                   # pipelines + Conftest policy
.github/workflows/    # CI wrapping ci/pipelines
VERSIONS.md           # engine/provider pins (proven vs scaffold)
```

The full intended tree, module boundaries, and the three-stage pipeline (resolve → provision →
assemble) are in `docs/02-architecture-phase3.md` §3–§4.

## Validate the schemas

```bash
python -m pip install jsonschema pyyaml
python tools/validate_schemas.py
python tools/validate_fixtures.py
```

## Plan the AWS lab example

```bash
cd roots/aws
tofu init
tofu validate
tofu plan -var-file=../../examples/aws-lab-single-site/terraform.tfvars.json
```

Replace placeholder AMIs before `apply`. Credentials via environment/identity only.

## Policy (optional)

Install [Conftest](https://www.conftest.dev/install/) (see `ci/README.md`), then:

```bash
conftest test -p ci/policy ci/policy/testdata/plan_ok.json
```

## Further reading

- Implementation status and decisions: `docs/08-implementation-status.md`
- CI pipelines: `ci/README.md`

## Ground rules (summary — full list in `CLAUDE.md`)

- No Versa application configuration in Terraform (that is Ansible's job).
- Local state only in V1; **never commit** state, plan files, or secrets (see `.gitignore`).
- Bootstrap is password SSH as `admin` (see `docs/security/bootstrap-credentials.md`). Passwords never appear in code, state, outputs, or reports.
- Images are user-supplied references; no hardcoded IDs.
- Do not pin provider versions until compatibility testing (record in `VERSIONS.md`).
