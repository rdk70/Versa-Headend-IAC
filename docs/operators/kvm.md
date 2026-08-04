# Operator guide — KVM (libvirt)

## What this root does

`roots/kvm` provisions the `lab-single-site` (or other) profile on a **remote**
libvirt hypervisor: networks (create or existing), domains (VMs), volumes from
qcow2 bases, then writes Ansible handoff under `out/<deployment_name>/`.

**Assumption:** the KVM host is always remote. Local `qemu:///system` is rejected.

## Connection

| Variable | Meaning | Example |
|---|---|---|
| `libvirt_uri` | **Required** remote URI | `qemu+ssh://user@kvm-host/system` |
| `libvirt_pool` | Storage pool on the remote host | `default` |
| `admin_boundary_ref` | Host/cluster label for the manifest | hostname |

Authenticate with **SSH keys** (or SSH agent) for `qemu+ssh://…`. Never put
passwords in tfvars.

```powershell
# Sanity-check SSH + libvirt before plan
ssh user@kvm-host virsh list --all
ssh user@kvm-host virsh pool-list --all
```

## Images (`images.*.identifier`)

`format` must be `qcow2`. The libvirt provider does **not** read arbitrary paths
only on the remote host. Use one of:

| Form | Meaning |
|---|---|
| Absolute/relative path (has `/` or `\`) | File on the **OpenTofu runner**; uploaded to the pool over SSH |
| `http://` / `https://` URL | Downloaded by the provider into the pool |
| Bare name (no slash) | **Existing volume name** already in `libvirt_pool` |

Prepare images with `versa-image-prep`. Never convert inside plan/apply.

**Profile disk size must be ≥ qcow2 virtual size** (same lesson as Proxmox/Azure).
Otherwise volume create fails when growing/shrinking the clone.

Register a remote file already on the host into the pool (then use the bare name):

```bash
# on the KVM host
sudo virsh pool-refresh default
# or copy into the pool path and refresh; confirm:
sudo virsh vol-list default
```

## Networks

- `ownership: create` — libvirt NAT network with the given CIDR  
- `ownership: use_existing` — `existing_ref` is the **libvirt network name**  
  Preflight (BR-11) fails if the network is missing / has no address pool when
  capacity requires one.

Bridged WAN/MGMT for real lab reachability is usually a pre-created host bridge
referenced via `use_existing`.

## Security

KVM V1 does **not** install cloud-style security groups. Restrict access on the
host (firewalld/iptables) or via Ansible. Manifest `security_control_ids` carries
a stub `kvm-host-firewall`.

## Inter-site

Physical/WAN DCI **must pre-exist**. Connectivity module emits `[]` for
single-site lab.

## Commands

```powershell
cd roots/kvm
tofu init
tofu plan -var-file="../../examples/kvm-lab-single-site/terraform.tfvars.json"
# tofu apply -var-file="../../examples/kvm-lab-single-site/terraform.tfvars.json"
```

## Outputs

Same as AWS: `manifest.json`, `inventory.ini`, `report.md` under `out/`.
SSH username in handoff is `admin` only (password out-of-band).
