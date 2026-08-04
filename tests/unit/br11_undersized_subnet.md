# BR-11 — capacity preflight blocks undersized existing subnet

The AWS `preflight` module reads existing subnets via data sources and fails
`plan`/`apply` **before** any Versa VM is created when free addresses or prefix
length cannot satisfy `resolved.capacity_requirements`.

## Manual demonstration

1. Create (or pick) a tiny subnet, e.g. `/28` with most addresses already used.
2. Point the example input at it:

```json
"networks": {
  "MGMT@primary": { "ownership": "use_existing", "existing_ref": "subnet-TOO-SMALL" },
  "CTRL@primary": { "ownership": "create", "cidr": "10.20.1.0/24" },
  "WAN1@primary": { "ownership": "create", "cidr": "10.20.2.0/24", "public": true }
}
```

3. Run `tofu plan` from `roots/aws`. Expect a precondition error resembling:

```text
BR-11: existing network MGMT@primary (...) has N free addresses but needs M —
free addresses, enlarge the subnet, or create a new network.
```

No `aws_instance` resources should be created while this gate fails.
