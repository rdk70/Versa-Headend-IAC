# modules/core (provider-neutral) — resolve path

Submodules: `profile-loader`, `topology-resolver`, `validation`, `naming`.
Input: `(profile, inputs, capabilities)`. Output: `resolved` conforming to
`../../schemas/resolved.schema.json`.

Manifest assembly: see `./manifest/`.

References no provider names — only capability descriptors. See
`docs/02-architecture-phase3.md` §4 and BR-01..BR-12 in §8.
