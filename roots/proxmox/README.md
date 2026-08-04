# roots/proxmox — thin composition root

Remote Proxmox VE API (`https://host:8006/`). Username in tfvars; **password is
prompted** (never stored in tfvars).

```powershell
# From repo root — prompts for password, then plans:
.\scripts\proxmox-plan.ps1

# Or apply:
.\scripts\proxmox-plan.ps1 apply
```

Manual alternative:

```powershell
$env:TF_VAR_proxmox_password = Read-Host "Proxmox password" -AsSecureString |
  ForEach-Object { ... }   # easier: use the script above
cd roots/proxmox
tofu plan -var-file="../../examples/proxmox-lab-single-site/terraform.tfvars.json"
```

See `docs/operators/proxmox.md`.
