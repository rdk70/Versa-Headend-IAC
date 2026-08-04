# Operator guide — Proxmox VE

## What this root does

`roots/proxmox` provisions `lab-single-site` (or other profiles) on a **remote**
Proxmox VE node via the HTTPS API, then writes Ansible handoff under `out/`.

## Connection & secrets

| Item | Where |
|---|---|
| API URL | `proxmox_endpoint` in tfvars (`https://host:8006/`) |
| API username | `proxmox_username` in tfvars (e.g. `root@pam`) |
| API password | **Prompted** via `scripts/proxmox-plan.ps1` — never in tfvars/git |
| SSH (file ops) | SSH agent + `proxmox_ssh_username` |
| Node name | `proxmox_node` (e.g. `pve`) |

### Recommended: password prompt helper

```powershell
# From repo root
.\scripts\proxmox-plan.ps1          # plan (default)
.\scripts\proxmox-plan.ps1 apply
.\scripts\proxmox-plan.ps1 init
```

The script asks for the Proxmox password, sets it only for that process via
`TF_VAR_proxmox_password`, then clears it when finished.

### Manual (same idea)

```powershell
$secure = Read-Host "Proxmox password" -AsSecureString
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
$env:TF_VAR_proxmox_password = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)

cd roots/proxmox
tofu plan -var-file="../../examples/proxmox-lab-single-site/terraform.tfvars.json"

Remove-Item Env:TF_VAR_proxmox_password
```

## Networks

- `ownership: use_existing` — bridge already on the node; `existing_ref` = name (`vmbr0`, …).
- `ownership: create` — OpenTofu creates a Linux bridge (no physical ports = isolated
  lab segment). Optional `existing_ref` sets the iface name (e.g. `vmbr1`); otherwise
  a role default is used. `cidr` is required; host gets `.1` on the bridge (no
  host default-route / gateway is set).

Typical lab: MGMT → `use_existing` `vmbr0`; CTRL/WAN → `create` `vmbr1`/`vmbr2`.

**MGMT CIDR must match the existing bridge.** If `vmbr0` is `10.78.16.1/16` on
the host, set `cidr` to `10.78.0.0/16` (not an unrelated `10.40.0.0/24`).
Preflight reads the bridge via the Proxmox API and **fails the plan** when the
planned CIDR ≠ the bridge’s real network.

**Guest IPs:** Proxmox cloud-init is attached as a planning hint. Versa appliance
images generally ignore NoCloud cloud-init and may keep DHCP on MGMT until the
Ansible project configures networking (same as KVM).

With **QEMU guest agent** enabled in the VM *and* running inside the guest image,
OpenTofu reads the **actual** address into `mgmt_address` / `ansible_host`, and
writes `versa_planned_mgmt_ip` (from the CIDR plan) so Ansible can connect first,
then configure the static IP. Defaults are **off** (`proxmox_guest_agent=false`)
because Versa appliances typically do not ship `qemu-guest-agent`.

**Disks:** after import, disk `size` must be **≥ qcow2 virtual size** (`qemu-img info`
on the host). Profile/sizing sets a default (VMS lab = 512 GB); override with
`proxmox_disk_gb` (e.g. `{ "vms": 600 }`) if the image is larger. Omitting size
makes the provider default to 8 GB and fails with “shrinking disks is not supported”.

## Images

Import qcow2 onto the datastore (via `versa-image-prep` / UI / `qm importdisk`),
then set `images.*.identifier` to the Proxmox file id
(e.g. `local:import/versa-director-23.1.2.qcow2`).

## Security / DCI

No cloud SGs. Host firewall / Ansible later. Inter-site DCI must pre-exist.
