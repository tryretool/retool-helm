# Contributing

## Every chart change

- Bump `version` in [charts/retool/Chart.yaml](charts/retool/Chart.yaml). CI fails without it.
- If you changed `charts/retool/values.yaml`, run `charts/retool/schema/generate.sh` and commit the result. It regenerates `charts/retool/README.md`, `charts/retool/values.schema.json` and the repo-root `values.yaml`; CI fails if they are out of date.
- When you add an option, cover it in a [charts/retool/ci/](charts/retool/ci) values file so CI renders and installs it.

## Documenting values

Helm validates every install, upgrade, `template` and `lint` against `values.schema.json`, so a wrong type breaks real deployments. Each key in `values.yaml` follows these rules:

```yaml
# Example (plain comments above `# --` stay out of the README):
#   pullPolicy: Always
# @schema type: string; enum: [Always, IfNotPresent, Never]
# -- Image pull policy for Retool containers.
pullPolicy: "IfNotPresent"
```

- **A `# --` description and an explicit `# @schema type`**, with the `# @schema` lines above the `# --` line. `generate.sh` fails if a described key has no type, also when it uses `$ref`.
- **Optional keys are real keys with an empty (`null`) value**, never commented out (neither tool sees comments) and never `""` (`quote` renders it differently). Add `null` to the type and a type hint: `# -- (string) ...`. Where a template treats `""` as unset, accept `""` too, so existing values files keep working.
- **Accept every type the templates accept:**
  - numbers rendered into a manifest: `type: [integer, string]; pattern: ^[0-9]+$; minimum: 0` (`pattern` only checks strings)
  - booleans rendered with `quote`: `type: [boolean, string]; enum: [true, false, "true", "false"]`
  - switches tested with `if`: `type: boolean` (the string `"false"` would turn them on)
  - resources: `type: object; $ref: schema/definitions.json#/definitions/resources`, with the defaults marked `# @schema hidden`
  - free-form Kubernetes structures (affinity, security contexts, `extraManifests`): open objects or arrays, with example defaults marked `# @schema hidden`
- **`enum` only for values Kubernetes or Retool would reject anyway.**
- **Required values** (only ones the chart can never work without) get `required` on the key and its parents, `minLength: 1`, and `# @default -- none (required)`, and keep the template's `required` check, since `--skip-schema-validation` bypasses the schema. Values required only in combination with other settings stay template checks.
- **`# @default --`** shows a default that a template computes.

Then add accept and reject cases for the keys to [.github/test_values_schema.py](.github/test_values_schema.py).

### Sections not yet annotated

Top-level sections marked `# @schema hidden` are left out of the schema (anything is accepted) and the README. To convert one, annotate every key as above, remove the marker, run `generate.sh`, and run `charts/retool/schema/compare-render.sh`: documentation changes must not change the rendered manifests, so every combination must report `same`.
