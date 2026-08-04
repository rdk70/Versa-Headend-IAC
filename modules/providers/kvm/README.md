# modules/providers/kvm

Consumes `resolved`, runs preflight (BR-11), then network / security / compute /
publish / connectivity, emits `provisioned`.

- Provider: `dmacvicar/libvirt`
- Images: `qcow2` via upload path, HTTP(S) URL, or **existing pool volume name**
  (bare name, no slash) — see `docs/operators/kvm.md`
- Connection: **remote only** via `libvirt_uri` (`qemu+ssh://user@host/system`)
- Networks: create libvirt NAT nets, or `use_existing` by network name
- Security groups: not native — host firewall / Ansible (empty control stub)
- Inter-site DCI: must pre-exist (`capabilities.intersite`)
