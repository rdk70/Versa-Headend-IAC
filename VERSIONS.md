# Version matrix

Pins are recorded after successful lab plan/apply (Q‑D1). Unproven scaffolds stay
unpinned until first green apply. **Lockfiles** for proven roots:
`roots/aws/.terraform.lock.hcl`, `roots/azure/.terraform.lock.hcl`,
`roots/proxmox/.terraform.lock.hcl`.

| Component | Constraint | Tested | Notes |
|---|---|---|---|
| OpenTofu | `>= 1.6.0` | 1.x lab | Primary engine |
| Terraform | compatible with above | _not primary_ | Keep HCL portable |
| hashicorp/aws | **6.55.0** (lockfile) | **lab apply** | Phase 4 — `roots/aws` |
| bpg/proxmox | **0.111.1** (lockfile) | **lab apply** | Phase 5 — `roots/proxmox` |
| hashicorp/azurerm | **4.81.0** (lockfile) | **lab apply** | Phase 5 — `roots/azure`; DSv3 sizes |
| hashicorp/random | **3.9.0** (lockfile) | azure lab | Platform VM password (state only) — `roots/azure` |
| hashicorp/local | **2.9.0** (lockfile) | proven roots | Manifest writer |
| hashicorp/external | **2.4.0** (lockfile) | proxmox lab | Proxmox root helper |
| hashicorp/google | unpinned | scaffold only | Phase 5 GCP |
| oracle/oci | unpinned | scaffold only | Phase 5 OCI |
| dmacvicar/libvirt | unpinned | scaffold only | Phase 5 KVM |
| hashicorp/vsphere | unpinned | scaffold only | Phase 5 |
| nutanix/nutanix | unpinned | scaffold only | Phase 5 |
| hashicorp/kubernetes | unpinned | scaffold only | Phase 5 OpenShift/KubeVirt |

## Process

1. Successful `tofu apply` on a root.
2. Copy versions from that root's `.terraform.lock.hcl` into this table.
3. Optionally add `required_providers` version constraints in the root.
4. Commit lockfiles once the team agrees pins are stable.

Do **not** pin all providers preemptively — brief forbids premature pinning.
