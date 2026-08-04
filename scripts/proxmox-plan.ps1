# Prompt for Proxmox password and run tofu plan/apply (password never written to disk).
#
# Usage (from repo root or anywhere):
#   .\scripts\proxmox-plan.ps1
#   .\scripts\proxmox-plan.ps1 apply
#   .\scripts\proxmox-plan.ps1 plan -VarFile "..\..\examples\proxmox-lab-single-site\terraform.tfvars.json"

param(
  [ValidateSet("plan", "apply", "validate", "init")]
  [string]$Action = "plan",

  [string]$VarFile = "",

  [string]$RootDir = ""
)

$ErrorActionPreference = "Stop"

if (-not $RootDir) {
  $RootDir = Join-Path $PSScriptRoot "..\roots\proxmox" | Resolve-Path
}

if (-not $VarFile) {
  $VarFile = Join-Path $PSScriptRoot "..\examples\proxmox-lab-single-site\terraform.tfvars.json" | Resolve-Path
}

Push-Location $RootDir
try {
  $secure = Read-Host "Proxmox password for API user" -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  try {
    $env:TF_VAR_proxmox_password = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    $env:PROXMOX_VE_PASSWORD = $env:TF_VAR_proxmox_password
  }
  finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) | Out-Null
  }

  switch ($Action) {
    "init" {
      # Always run from roots/proxmox (not scripts/). Use -upgrade to refresh the lock file.
      tofu init -upgrade
    }
    "validate" {
      tofu validate
    }
    "plan" {
      tofu plan -var-file="$VarFile"
    }
    "apply" {
      tofu apply -var-file="$VarFile"
    }
  }
}
finally {
  Remove-Item Env:TF_VAR_proxmox_password -ErrorAction SilentlyContinue
  Remove-Item Env:PROXMOX_VE_PASSWORD -ErrorAction SilentlyContinue
  Pop-Location
}
