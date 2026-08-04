# modules/providers/openshift

Consumes `resolved`, runs preflight (BR-11), then network / security / compute /
publish / connectivity, emits `provisioned`.

- Providers: `hashicorp/kubernetes` + KubeVirt CRDs (`kubernetes_manifest` / VirtualMachine)
- Images: ContainerDisk / DV source URL or PVC name (`format: qcow2|image`)
- Auth: kubeconfig via `KUBECONFIG` or in-cluster — never tfvars
- Networks: Multus NAD create or `use_existing` NAD name; pod network for MGMT lab default
- Inter-site DCI must pre-exist; OpenShift cluster must pre-exist
