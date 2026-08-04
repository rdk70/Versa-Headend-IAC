# roots/kvm — thin composition root

Declares the libvirt provider against a **remote** hypervisor, then:

1. `modules/core` → `resolved`
2. `modules/providers/kvm` → `provisioned`
3. `modules/core/manifest` → handoff artifacts

`libvirt_uri` must be remote (`qemu+ssh://…` or `qemu+tcp://…`). Local
`qemu:///system` is rejected. Local state only (V1 / DR-11).

See `docs/operators/kvm.md`.

```powershell
cd roots/kvm
tofu init
tofu plan -var-file="../../examples/kvm-lab-single-site/terraform.tfvars.json"
```
