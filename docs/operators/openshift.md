# Operator guide — OpenShift / KubeVirt

## What this root does

`roots/openshift` creates Multus NADs + KubeVirt `VirtualMachine` objects in a
namespace, then writes handoff under `out/`.

## Prerequisites

- OpenShift cluster (pre-existing)
- KubeVirt + CDI operators
- Multus for secondary NICs
- Storage class for DataVolumes (when using HTTP qcow2 import)

## Connection

| Item | Where |
|---|---|
| Boundary | `admin_boundary_ref` = API URL / cluster id |
| Auth | `KUBECONFIG` or `kubeconfig_path` |
| Namespace | `openshift_namespace` |

## Images

- Container disk ref (no `http`) → `containerDisk`
- `https://…` URL → CDI `DataVolume` import
