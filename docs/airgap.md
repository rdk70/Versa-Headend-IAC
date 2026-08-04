# Air-gap / offline packaging (Q‑D8)

Delivered in Phase 6. CI/schema validation does not require cloud access; provider
`init` still needs a plugin mirror in true air-gap. See `docs/08-implementation-status.md`.

V1 assumes connected registries for provider plugins. For air-gapped sites,
prepare mirrors **before** `tofu init`.

## What to mirror

| Artifact | Source | Mirror target |
|---|---|---|
| OpenTofu binary | GitHub releases | Internal file share / artifactory |
| Provider plugins | `registry.opentofu.org` / Terraform Registry | Local filesystem mirror or internal registry |
| Module sources | This git repo | Internal git |
| Images | `versa-image-prep` outputs | Datastore / gallery / pool **inside** the boundary |
| Python deps (schema tools) | `jsonschema`, `pyyaml` | Vendored wheelhouse |

## Provider plugin mirror (example)

```bash
# On a connected jumphost
tofu providers mirror -platform=linux_amd64 /mirror/tofu-providers

# Air-gapped root — filesystem mirror
export TF_CLI_CONFIG_FILE=/path/to/.tofurc
```

`.tofurc` / `.terraformrc`:

```hcl
provider_installation {
  filesystem_mirror {
    path    = "/mirror/tofu-providers"
    include = ["registry.opentofu.org/*/*"]
  }
  direct {
    exclude = ["registry.opentofu.org/*/*"]
  }
}
```

Commit `.terraform.lock.hcl` once pins are recorded in `VERSIONS.md`.

## Images

Never download/convert inside `plan`/`apply`. Stage qcow2/OVA/AMI/VHD/gallery
artifacts via `versa-image-prep` onto the air-gapped store; point
`images.*.identifier` at those refs only.

## Docs offline bundle (checklist)

- [ ] This repo (tagged release)
- [ ] `docs/` including operators + lifecycle + this file
- [ ] `schemas/` + `profiles/`
- [ ] `VERSIONS.md` + lockfiles
- [ ] Provider mirror tarball
- [ ] Image catalog (checksums) from image-prep

## Out of scope for V1

Remote state backends, automatic plugin download through corporate proxies
without a mirror, and marketplace image pulls at apply time.
