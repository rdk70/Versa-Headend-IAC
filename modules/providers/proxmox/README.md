# modules/providers/proxmox

Consumes `resolved`, runs preflight, maps existing bridges, creates VMs via
`bpg/proxmox`, emits `provisioned`.

- Endpoint: remote HTTPS API only (`https://host:8006/`)
- Auth: password prompted (`scripts/proxmox-plan.ps1`); never in tfvars
- Networks: `create` (software Linux bridge) or `use_existing` (`vmbr0`, …)
- Images: Proxmox `file_id` for imported qcow2 (from `versa-image-prep`)
- DCI: must pre-exist
