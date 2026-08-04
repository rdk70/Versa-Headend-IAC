# Bootstrap SSH credentials (Ansible out-of-band)

Terraform **never** injects, stores, or emits bootstrap passwords. The handoff
carries `ssh_username: admin` only. Ansible (or the operator) supplies the
password from a vault/CI secret store and **rotates immediately** (DR-8 / DR-9).

## Defaults (username always `admin`)

| Component | Version / condition | Initial SSH password |
|---|---|---|
| Director, Analytics, Controller/VOS, VMS, Concerto **&lt; 13.1** | All releases covered by DR-8 | `versa123` |
| **Concerto 13.1 and above** | Product default change | `Versa@N3twork5sjc` |

Our `lab-single-site` example uses Concerto **13.1.1** → use the Concerto 13.1+
password for that node until Ansible rotates it.

## Rules

- Do **not** put these passwords in `*.tfvars`, Terraform code, state, inventory,
  `manifest.json`, or `report.md`.
- Ansible inventory groups already separate `concerto` hosts — use group/host
  vault vars keyed by component (and Concerto major version when needed).
