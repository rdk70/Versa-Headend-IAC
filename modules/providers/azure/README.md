# modules/providers/azure

Consumes `resolved`, runs preflight, creates VNet/subnets/NSGs/NICs/VMs/Public IPs
via `hashicorp/azurerm`, emits `provisioned`.

- Auth: Azure CLI / `ARM_*` env / managed identity — never in tfvars
- Networks: create VNet+subnets or `use_existing` subnet resource IDs
- Images: user-supplied managed/gallery image resource ID (`format: vhd`)
- Public: per-node Public IP on published MGMT (`direct_ip`); no LB/WAF
- ExpressRoute: must pre-exist (capabilities.intersite.must_preexist)
