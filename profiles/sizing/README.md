# Sizing reference (S-02 tiers)

JSON files keyed by `sizing_ref` in profile components (e.g. `250-cpe`).

Values are **placeholders** derived from public Versa cloud sizing hints (instance families
such as `c5.4xlarge` / `c5n.4xlarge`). Replace with authoritative portal/SE numbers before
production use. The IaC resolves `cpu` / `memory_gb` / `storage` into `resolved.nodes[].sizing`
and uses `aws_instance_type` only inside the AWS provider layer.
