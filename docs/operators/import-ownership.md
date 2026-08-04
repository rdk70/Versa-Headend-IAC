# Import / ownership modes (Q‑D2)

V1 ships **`create`** and **`use_existing`** as first-class network ownership
modes. Automated bulk discovery / `tofu import` helpers are **deferred**.

## Modes

| Mode | Meaning | Operator supplies |
|---|---|---|
| `create` | This deployment creates the network object | `cidr` (required) |
| `use_existing` | Attach to a pre-created network | `existing_ref` (VPC subnet ID, bridge name, VNet subnet, etc.) |
| `import` | Reserved in schemas for adopt-into-state | Manual `tofu import` today |

## Manual import (break-glass)

1. Create or identify the cloud/on-prem object outside this root (or leftover from a prior lab).
2. Add the matching address to state, e.g.:

   ```bash
   tofu import 'module.aws.module.network.aws_subnet.created["MGMT@primary"]' subnet-0abc123
   ```

   Exact addresses differ per provider module — use `tofu state list` on a
   fresh plan as a template, or read `modules/providers/<env>/network/`.

3. Set the input network to `ownership: use_existing` (preferred going forward)
   **or** leave `import` only if you are mid-migration and document it in the
   deployment notes.
4. `tofu plan` must show **no destroy/recreate** of the imported object.

## Guidance

- Prefer **`use_existing`** over `import` for steady-state: the object is owned
  outside this deployment and only referenced.
- Prefer **`create`** for greenfield labs.
- Never put provider credentials in tfvars; import uses the same env/identity as apply.
- Images remain user-supplied refs — importing a VM does **not** register an
  image; point `images.*` at the AMI/gallery/file_id you already prepared.
