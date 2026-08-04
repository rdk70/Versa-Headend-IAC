# Operator guide — Azure

## What this root does

`roots/azure` provisions `lab-single-site` (or other profiles) in an Azure
subscription, then writes Ansible handoff under `out/`.

## Connection & secrets

| Item | Where |
|---|---|
| Subscription | `admin_boundary_ref` in tfvars (GUID) |
| Auth | `az login` or `ARM_CLIENT_ID` / `ARM_CLIENT_SECRET` / `ARM_TENANT_ID` / `ARM_SUBSCRIPTION_ID` |
| Location / AZ | `site_mapping.primary.region` (e.g. `eastus`), `.zone` (`1`/`2`/`3`) |
| VNet CIDR | `vnet_cidr` (root-only) |

**Never** put client secrets or passwords in tfvars.

## Networks

- `ownership: create` — VNet + subnets from `vnet_cidr` / per-role CIDRs
- `ownership: use_existing` — `existing_ref` = full subnet resource ID

Public MGMT/WAN1 subnets get a default route to Internet (lab). No load balancers.

## Images

`images.*.format` must be `vhd`. `identifier` is a managed image or gallery
version resource ID (user-supplied; no hardcoded IDs in modules).

Azure VM create requires a platform admin user (`azureuser` + random password
held only in state, never outputted). That is **not** the Versa bootstrap
account (`admin` / out-of-band password for Ansible).

## Security / DCI

NSGs per component type (HTTPS 443 public on Director/Analytics/Concerto; Ansible
SSH from runner CIDRs; headend VNet mesh; Controller WAN UDP). ExpressRoute must
pre-exist if used later (`capabilities.intersite.must_preexist`).

## Lab lessons (recorded)

- **Region vs image:** Managed images are regional — `site_mapping.primary.region` must match the image/gallery location (RG name alone is not enough).
- **Availability zones:** Some regions (e.g. `westus`) have no zones; use `zone: ""` when required by quota/AZ layout.
- **SKUs:** Lab used **Standard_D*s_v3** when DSv5 family quota was zero (`modules/providers/azure/compute`).
- **Destroy / recreate:** VNet delete fails while **Bastion** or other dependents exist; remove orphans or `az group delete` and `az group wait --deleted` before re-applying the same deployment name.
- **State:** After out-of-band RG delete, remove stale `terraform.tfstate*` only when Azure objects are gone; avoid applying against deleted resource IDs.
- **Provider:** `azurerm` provider `features { resource_group { prevent_deletion_if_contains_resources = false } }` in `roots/azure` for lab RG lifecycle.
- **VHD images:** Copy blobs + `az image create` when managed-disk copy from unmanaged sources fails.

See `docs/08-implementation-status.md` for the full project decision log.

## Provider block (resource group deletion)

`roots/azure` sets `azurerm` provider feature
`prevent_deletion_if_contains_resources = false` on the resource group. That
**relaxes Azure RG-level deletion protection** so lab destroy/recreate cycles can
finish when dependents are already gone — it is not a substitute for node safety.
Versa node VMs use VM-level `lifecycle { prevent_destroy = true }` in the Azure
compute module instead. Operators who need strict RG-level guards should set this
feature back to `true` and follow `docs/lifecycle.md` for break-glass destroys.
