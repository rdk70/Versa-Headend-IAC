#!/usr/bin/env bash
# fmt + validate for each root that has been init'd or can init without creds.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

if command -v tofu >/dev/null 2>&1; then
  TF=tofu
elif command -v terraform >/dev/null 2>&1; then
  TF=terraform
else
  echo "ERROR: tofu/terraform not on PATH" >&2
  exit 1
fi

$TF fmt -check -recursive modules roots examples || {
  echo "ERROR: run '$TF fmt -recursive modules roots examples'" >&2
  exit 1
}

# Proven roots: full init+validate (lockfiles committed under roots/{aws,azure,proxmox}).
PROVEN_ROOTS=(aws azure proxmox)
for root in "${PROVEN_ROOTS[@]}"; do
  dir="$ROOT/roots/$root"
  echo "==> validate roots/$root (proven)"
  (
    cd "$dir"
    $TF init -backend=false -input=false >/dev/null
    $TF validate
  )
done

# Scaffold-only roots: fmt is checked repo-wide above; skip tofu validate here because
# init downloads many provider plugins and CI has no mirror for every scaffold yet.
SCAFFOLD_ROOTS=(kvm gcp oci vsphere nutanix openshift)
for root in "${SCAFFOLD_ROOTS[@]}"; do
  dir="$ROOT/roots/$root"
  if [[ -f "$dir/main.tf" ]]; then
    echo "==> skip validate roots/$root (scaffold — fmt only)"
  fi
done

echo "OK fmt-validate pipeline"
