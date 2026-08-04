# Operator guide — Nutanix

## What this root does

`roots/nutanix` provisions AHV VMs via Prism, then writes handoff under `out/`.

## Connection

| Item | Where |
|---|---|
| Boundary | `admin_boundary_ref` = cluster UUID |
| Endpoint | `nutanix_endpoint` |
| Auth | `NUTANIX_USERNAME` / `NUTANIX_PASSWORD` (or root vars; never commit) |

## Networks

`create` = VLAN subnet on the cluster; `use_existing` = subnet UUID.

## Images

Prism image name or UUID in `images.*.identifier` (`qcow2` / `ova` / `image`).
