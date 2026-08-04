# Example: Proxmox lab-single-site (release 23.1)

Same profile as AWS/KVM lab on a **remote** Proxmox VE cluster.

## Auth

- Username: `proxmox_username` in this file (default `root@pam`)
- Password: **do not put in this file** — use the prompt helper:

```powershell
.\scripts\proxmox-plan.ps1
.\scripts\proxmox-plan.ps1 apply
```

## Networks

- MGMT: `use_existing` `vmbr0` — **CIDR must match the bridge's real L3**
  (this host: `10.78.0.0/16`, gateway `10.78.0.1`). Preflight errors if tfvars
  CIDR ≠ bridge network (e.g. fictional `10.40.0.0/24` on `vmbr0`).
- CTRL / WAN1: `create` `vmbr1` / `vmbr2` (software bridges; lab `10.40.x.0/24`)

Planned static IPs go into the manifest as `versa_planned_mgmt_ip`. **Actual**
`ansible_host` comes from the QEMU guest agent when the image runs
`qemu-guest-agent` (see `proxmox_guest_agent` / `proxmox_wait_for_guest_ip`).
Versa qcow2 images that lack the agent keep DHCP until Ansible; inventory then
falls back to the planned IP unless you disable the wait and discover another way.

VMS (lab: 1 node) needs `images.vms` pointing at an imported
`versa-msgservice-*.qcow2` on the `import` datastore.

## Images

Storage ID is **`import`** (path `/mnt/pve/import-store`). File IDs:

`import:import/<filename>.qcow2`

VM disks still land on `proxmox_datastore` (default `local-lvm`).

## Plan

```powershell
.\scripts\proxmox-plan.ps1 init
.\scripts\proxmox-plan.ps1
```
