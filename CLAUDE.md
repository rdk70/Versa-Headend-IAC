# CLAUDE.md — project context for AI agents

> Read this first. It orients any AI assistant (Claude Code, Cursor, etc.) to the project's
> state, the non-negotiable rules, and the immediate task. The authoritative detail lives in
> `docs/`; the machine contracts live in `schemas/`.
>
> **Delivery status and lab decisions:** `docs/08-implementation-status.md`

## What this is
OpenTofu-primary (Terraform-compatible) infrastructure-as-code that **provisions** Versa Networks
headend infrastructure and performs **only minimal bootstrap**. A **separate Ansible project**
performs all Versa application configuration. **This repo must never do Versa application config.**

## Current status
- **Phase 1 & 2** (research + ratified requirements): **COMPLETE** → `docs/01-requirements-rev2.md`.
- **Phase 3** (architecture + schemas): **COMPLETE** → `docs/02-architecture-phase3.md` + `schemas/`.
- **Phase 4** (AWS `lab-single-site` end-to-end): **COMPLETE** — live apply.
- **Phase 5** (provider expansion): **COMPLETE (scaffold)** — all 9 DR-6 env types have
  `modules/providers/*` + `roots/*` + examples/docs/fixtures. **Live apply proven:** AWS,
  Proxmox, Azure. Other env types remain scaffold-only until labs exist (**not blocking** V1 close).
- **Phase 6** (hardening / ops / CI): **COMPLETE** → `docs/06-phase6.md`.
- **Phase 7** (V1 completeness): **COMPLETE** → `docs/07-phase7.md`. **V1** tagged `v1.0.0` (schemas frozen at 1.0 additive-only; proven providers AWS/Azure/Proxmox; local state; `direct_ip` publish).

## Immediate task — V1 maintenance
V1 close is done. Default work is **maintenance** on this repo (validators, CI, operator docs) and the **separate Ansible companion project** for Versa application configuration — not new V1 scope (no remote state, LBs, or app config in Terraform).

Keep validators green:

```powershell
python tools/validate_schemas.py
python tools/validate_fixtures.py
```

Optional follow-ups (not blocking): prove more Phase 5 scaffolds when labs exist; wire `prevent_destroy` on remaining provider compute modules when those roots are hardened.

**Interface layouts:** `docs/03-interface-layout.md` is ratified content (DR-7/12/14) — treat as authoritative alongside requirements §12.

Do **not** add remote state, LBs, or Versa app config.

## Key execution decisions (do not regress)
- **Phase 5 proof scope:** Scaffold all nine env types; live apply only where lab exists (AWS, Proxmox, Azure so far).
- **Profiles:** `lab-single-site` **v1.1.0** includes **1× VMS** (lab). `prod-ha-single-site` added for single-site HA catalog (not dual-site).
- **Node IDs:** Ranks in the instance id are `pri`, `sec`, `ter`, `quad`, `quin`, and `arb` (`dir-pri-1`, `dir-sec-1`, `dir-arb-1`). Repeated members with no explicit rank take the rank from position (`ctrl-sec-1`, `svnf-sec-1`). A single lab node is `<short>-pri-1`.
- **Lifecycle:** `prevent_destroy = true` (literal) on Versa node VMs for **AWS, Azure, Proxmox**; root flags `allow_node_replace` / `allow_deployment_destroy` document intent — see `docs/lifecycle.md` for OpenTofu literal limitation and break-glass.
- **Handoff:** `out/<deployment>/` — `manifest.json`, **`manifest.yaml`**, `inventory.ini`, `report.md` (no secrets).
- **CI / policy:** `ci/pipelines/`, `ci/policy/` (Conftest), `.github/workflows/ci.yml` — install Conftest per `ci/README.md`.
- **Schemas:** Input may include optional per-network `gateway`; OCI capabilities use `availability_domain` / `fault_domain`.

## Non-negotiable rules (ratified — DR-1…DR-16 in `docs/01-requirements-rev2.md`)
- **Boundary:** one environment type + one administrative boundary per root deployment.
- **No app config in Terraform:** HA/cluster formation, TLS cert attachment, credential rotation, Secure-Mode/FIPS enablement → **Ansible**. Do not use `remote-exec`/`local-exec`/SSH provisioners as the primary mechanism.
- **Bootstrap:** password-only SSH, username `admin`. Supported versions are release **23.1**, Concerto **13.1**, and VMS **5.3**. Default password is `versa123` for Director/Analytics/VOS/VMS; **Concerto 13.1** default is `Versa@N3twork5sjc` (see `docs/security/bootstrap-credentials.md`). Terraform never injects or emits passwords; they must appear in **no** code, state, output, inventory, or report. Ansible supplies them out-of-band and rotates immediately.
- **Secrets:** provider credentials via environment/identity only; **never** in `*.tfvars` or version control.
- **State:** **LOCAL only** in V1. No remote backend. State + plan files are git-ignored.
- **Public HTTPS:** per-node public IP on 443 (`direct_ip`). **No** load balancers / WAF / DDoS / rate-limiting in V1.
- **SSH:** default-closed; enabling requires an explicit flag + admin CIDR(s) + rejection of `0.0.0.0/0`.
- **Images:** user-supplied references (id/URI/name + format + checksum). **No hardcoded image IDs.** Image prep in sibling `versa-image-prep`.
- **FIPS:** explicit `fips_mode` flag; image-name check for Director/Analytics/Concerto only.
- **Versions:** OpenTofu primary, Terraform compatible. Pin after testing in `VERSIONS.md`.

## The contracts (validated JSON Schema, Draft 2020-12)
Pipeline: `inputs → [core RESOLVE] → resolved → [provider PROVISION] → provisioned → [core ASSEMBLE] → manifest`
Validate: `python tools/validate_schemas.py` / `python tools/validate_fixtures.py`

## Do NOT
Do not: write Versa application configuration; hardcode secrets or image IDs; use SSH provisioners as the default; claim FIPS/STIG/secure-mode compliance from image choice alone; add remote state in V1; or add load balancers in V1.
