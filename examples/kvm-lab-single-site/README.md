# Example: KVM lab-single-site (release 23.1)

Same profile as AWS/Azure/Proxmox (`lab-single-site` v1.1.0 including VMS), on a
**remote** libvirt host.

## Prerequisites

- OpenTofu ≥ 1.6
- SSH key access to the KVM host
- `libvirt_uri` such as `qemu+ssh://user@host/system` (local `qemu:///system` rejected)
- Storage pool `libvirt_pool` on that host
- QCOW2 images via one of: local path (upload), HTTP(S) URL, or existing pool volume name

## Credentials

No secrets in tfvars. Use SSH keys / agent for `qemu+ssh://…`.

## Plan / apply

```powershell
cd roots/kvm
tofu init
tofu plan  -var-file="../../examples/kvm-lab-single-site/terraform.tfvars.json"
tofu apply -var-file="../../examples/kvm-lab-single-site/terraform.tfvars.json"
```

Edit `libvirt_uri`, `admin_boundary_ref`, and `images.*.identifier` before apply.
Handoff lands under `out/hq-kvm-lab/`.
