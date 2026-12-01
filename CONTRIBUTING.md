# Contributing

## Every chart change

- Bump `version` in [charts/retool/Chart.yaml](charts/retool/Chart.yaml). CI fails without it.
- If you changed `charts/retool/values.yaml`, run `charts/retool/schema/generate.sh` and commit the result. It regenerates `charts/retool/README.md`, `charts/retool/values.schema.json` and the repo-root `values.yaml`; CI fails if they are out of date.
- When you add an option, cover it in a [charts/retool/ci/](charts/retool/ci) values file so CI renders and installs it.

## Documenting values

`values.yaml` is annotated for two tools. [helm-docs](https://github.com/norwoodj/helm-docs) builds the README table from the `# --` comments, and [helm-values-schema-json](https://github.com/losisin/helm-values-schema-json) builds `values.schema.json` from the `# @schema` comments. See their docs for the syntax; `image` in `values.yaml` is a complete example. Helm checks every install and upgrade against the schema, so a type that's too narrow breaks real deployments. On top of the tools' syntax, this chart follows a few conventions:

- Every documented key declares its type, and `generate.sh` fails if one doesn't. A type guessed from the default value is usually narrower than what the templates accept, and it changes whenever someone edits the default.
- `# @schema` lines go above `# --`, because helm-docs reads everything from `# --` down to the key as the description. Examples go above both, as plain comments.
- Optional keys stay in the file with an empty value instead of being commented out, so both tools see them. Use `null` rather than `""`, because `quote` renders the two differently.
- Types are as wide as the templates allow, so values files that work today keep validating. A number rendered into a manifest also works as a numeric string, a boolean rendered with `quote` also works as `"true"`, and an empty string is fine wherever a template treats it as unset. Switches tested with `if` are the exception: the string `"false"` counts as true, so they only accept booleans.
- An `enum` rejects everything it doesn't list, and only a new chart release can fix a list that's too narrow. Use one only when the full set of valid values is fixed and known, and include everything Kubernetes accepts, such as `""` where Kubernetes fills in a default.
- Mark a value required only if the chart can never work without it, and keep the template's own check too, since `--skip-schema-validation` skips the schema. Values that are required only together with other settings stay template checks.
- Unknown keys are rejected, so a typo fails validation instead of being ignored. Free-form maps such as labels, annotations, `env` and affinity need `additionalProperties: true`. A key the templates read but `values.yaml` must leave out (checked with `hasKey`, a fallback, or a removed key the chart explains) goes in [charts/retool/schema/unlisted-values.yaml](charts/retool/schema/unlisted-values.yaml).

When you document keys, add tests to [.github/test_values_schema.py](.github/test_values_schema.py) for the choices the schema makes: a type wider than the default, an enum or pattern, or a switch that rejects strings. A plain type needs no test. Documentation and schema changes must not change the rendered manifests: [charts/retool/schema/compare-render.sh](charts/retool/schema/compare-render.sh) must report `same` for every combination.
