# Operator guide — vSphere

## What this root does

`roots/vsphere` clones OVA/OVF templates on **vCenter**-managed ESXi, then writes
handoff under `out/`.

## Connection

| Item | Where |
|---|---|
| Boundary | `admin_boundary_ref` = vCenter FQDN |
| Auth | `VSPHERE_USER` / `VSPHERE_PASSWORD` / `VSPHERE_SERVER` |
| Placement | `vsphere_datacenter`, `vsphere_cluster`, `vsphere_datastore` |

**vCenter is required** (not ESXi-only).

## Networks

Prefer `use_existing` port groups / DPGs. Create mode builds a host port group on
`vSwitch0` (lab only).

## Images

`format`: `ova` / `ovf` / `iso`. `identifier` = **template VM name** in the datacenter.

## NIC model

VMXNET3; interface order follows profile `pos` (BR-04).
