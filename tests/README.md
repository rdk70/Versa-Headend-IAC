# tests

## Local validation (Phase 4 — no cloud CI)

```bash
pip install jsonschema pyyaml
python tools/validate_schemas.py
python tools/validate_fixtures.py
```

## Layout

| Path | Purpose |
|---|---|
| `unit/` | BR-/AR- and resolver fixtures (expand with `tofu test`) |
| `contract/fixtures/` | Canonical resolved / provisioned / manifest documents |
| `integration/` | Gated plan/apply smoke (opt-in; not run by default) |

## BR-11 undersized subnet

See `unit/br11_undersized_subnet.md` for how to demonstrate the preflight gate
with a `use_existing` subnet that is too small.
