# Lifecycle procedures (§31 / architecture §13)

Infrastructure lifecycle only. **Versa application** cluster membership, HA
formation, and config drift remain **Ansible**.

Implementation status: `docs/08-implementation-status.md` (which providers have
`prevent_destroy` on node VMs today).

## Intent flags (roots)

| Intent | Flag (default `false`) | Scope |
|---|---|---|
| Replace a node VM/instance | `allow_node_replace` | Single node recreate |
| Destroy entire deployment | `allow_deployment_destroy` | Root tear-down |

Set the flag explicitly, review the plan, then clear it after the apply.

### OpenTofu limitation (important)

`lifecycle.prevent_destroy` **must be a literal** `true`/`false` — it cannot
reference variables. Proven providers (AWS, Azure, Proxmox) ship with
`prevent_destroy = true` on Versa node VMs.

Root flags are **operator intent** (plan visibility + report). To actually
replace or destroy a protected node you must temporarily flip the literal in
the provider compute module (break-glass below), then restore it.

---

## 1. Replace a node

1. Confirm Ansible has drained / reconfigured the Versa role if required.
2. Snapshot or backup per site practice (hypervisor snapshot, AMI, etc.).
3. Set `allow_node_replace = true` in the root tfvars (or `-var`).
4. **Break-glass:** in `modules/providers/<env>/compute/main.tf`, set
   `prevent_destroy = false` on the node VM resource (literal).
5. `tofu plan` — confirm **only** the intended node (and dependent NICs/disks) replace.
6. `tofu apply`.
7. Restore `prevent_destroy = true`; set `allow_node_replace = false`.
8. Re-run Ansible against the new instance.

Terraform must **not** inject bootstrap passwords; Ansible supplies them out-of-band.

---

## 2. Remove a node (profile shrink)

1. Update the **profile** (or stop using a custom override) so the node is no longer required.
2. Break-glass `prevent_destroy = false` for that apply if the node resource is protected.
3. Plan with the new profile version; confirm destroy of that node only.
4. Apply; restore `prevent_destroy`; refresh Ansible inventory from `out/<deployment>/`.

---

## 3. Destroy a site (multi-site profiles)

1. Remove the site from the profile / mapping.
2. Break-glass as needed for protected resources in that site.
3. Plan; confirm only that site's networks/nodes are destroyed.
4. Apply after backup; refresh handoff.

---

## 4. Destroy a deployment

1. Confirm nothing else depends on the RG/VPC/VMs.
2. Set `allow_deployment_destroy = true`.
3. **Break-glass:** set `prevent_destroy = false` on node VM resources (or destroy
   outside OpenTofu only after state is reconciled — see Azure operator notes).
4. Prefer `tofu destroy -var-file=…` from the root (keeps state consistent).
5. If the cloud API leaves orphans (e.g. Azure Bastion), finish with provider
   tooling (`az group delete`) **after** state matches reality.
6. Delete local `terraform.tfstate*` only when the objects are gone.
7. Restore `prevent_destroy = true` in git; clear flags; remove `out/<deployment>/` if desired.

---

## Boundary reminders

- **Infra replace ≠ Versa config drift.** Report/Ansible own application health.
- **No remote state in V1** — protect local state files; they are git-ignored.
- **Never** put secrets in tfvars, state outputs, inventory, or the report.
