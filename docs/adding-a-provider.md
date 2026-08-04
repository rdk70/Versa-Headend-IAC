# Adding a provider

Recipe from architecture §5.3. **Do not change** `modules/core`, profiles, or
schemas unless the shared contracts themselves change.

## Steps

1. **`modules/providers/<env>/capabilities.json`**  
   Declare `image_formats`, network/public/intersite/placement abilities, limits.
   Validate against `schemas/capabilities.schema.json`.

2. **Implement stages** (same contract as AWS):  
   `preflight` → `network` → `security` → `compute` → `publish` → `connectivity`  
   Input: `resolved`. Output: `provisioned` (`schemas/provisioned.schema.json`).

3. **`roots/<env>/`**  
   Thin root: provider block + call `modules/core` → `modules/providers/<env>` →
   `modules/core/manifest`. Local state only in V1.

4. **Tests**  
   - Contract fixture(s) under `tests/contract/fixtures/`  
   - At least one `examples/<env>-lab-*/`

5. **Docs**  
   - `docs/operators/<env>.md`  
   - Record tested provider pins in `VERSIONS.md` after a successful plan/apply

6. **Lifecycle (when provider is production-hardened)**  
   Add `lifecycle { prevent_destroy = true }` on Versa node VM resources (literal;
   see `docs/lifecycle.md`). Root flags `allow_node_replace` / `allow_deployment_destroy`
   are already standard on roots.

## Extensibility acceptance test

A new provider must pass the same resolved→provisioned contract without core
forks for provider names. Core adapts only to **capabilities**.

## Priority (DR-6)

AWS → **KVM** → Proxmox → vSphere → Azure → GCP → OCI → Nutanix → OpenShift/KubeVirt.

Lab progress may skip a provider when the environment is unavailable (e.g. Azure
before vSphere). Record the active target in `CLAUDE.md`.
