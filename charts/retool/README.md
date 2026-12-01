# retool

Deploy self-hosted Retool on Kubernetes.

Release notes are on the [releases page](https://github.com/tryretool/retool-helm/releases).

## Installing

```bash
helm repo add retool https://charts.retool.com
helm repo update
helm install my-retool retool/retool -f values.yaml
```

`image.tag` has no default and must be set to a specific Retool version. Start from the chart's [values.yaml](values.yaml), which documents every option inline.

## Validating your values

The chart ships a [`values.schema.json`](values.schema.json). Helm checks your values against it on every `helm install`, `helm upgrade`, `helm template` and `helm lint`, so a mistyped value fails before anything reaches the cluster. To check a values file without installing:

```bash
helm template my-retool retool/retool -f values.yaml > /dev/null
```

Editors that understand JSON Schema can use the same file for completion and inline docs. For example, with the VS Code YAML extension, add this to the top of your values file:

```yaml
# yaml-language-server: $schema=https://raw.githubusercontent.com/tryretool/retool-helm/main/charts/retool/values.schema.json
```

## Values

This table and `values.schema.json` are generated from the comments in [values.yaml](values.yaml). Sections not listed here yet are still documented by the comments in `values.yaml`, and are not validated by the schema.

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| nameOverride | string | `nil` | Override the chart name used in resource names. |
| fullnameOverride | string | `nil` | Override the full name used for resource names. Truncated to 63 characters. |
| config.licenseKey | string | `"EXPIRED-LICENSE-KEY-TRIAL"` | Retool license key. Ignored when `config.licenseKeySecretName` is set. |
| config.licenseKeySecretName | string | `nil` | Name of an existing Secret holding the license key. Use instead of `config.licenseKey`. |
| config.licenseKeySecretKey | string | `license-key` | Key in `config.licenseKeySecretName` holding the license key. |
| config.useInsecureCookies | bool | `false` | Serve the session cookie without the `Secure` flag. Only enable this when Retool is served over plain HTTP. |
| config.dbConnectorTimeout | int | Retool's built-in default (120000) | Query timeout in milliseconds. Sets `DBCONNECTOR_QUERY_TIMEOUT_MS`. |
| config.postgresPoolMaxSize | int | `10` | Maximum Postgres pool connections for the backend. Sets `DBCONNECTOR_POSTGRES_POOL_MAX_SIZE`; empty uses Retool's built-in default. |
| config.auth.google.enabled | bool | `true` | Set the `CLIENT_ID` and `CLIENT_SECRET` env vars for Google SSO. Defaults to true for backwards compatibility. |
| config.auth.google.clientId | string | `nil` | Google OAuth client ID. |
| config.auth.google.clientSecret | string | `nil` | Google OAuth client secret. Ignored when `clientSecretSecretName` is set. |
| config.auth.google.clientSecretSecretName | string | `nil` | Name of an existing Secret holding the Google client secret. Use instead of `clientSecret`. |
| config.auth.google.clientSecretSecretKey | string | `google-client-secret` | Key in `clientSecretSecretName` holding the Google client secret. |
| config.encryptionKey | string | `nil` | Key used to encrypt secrets stored in the Retool database. Required on first install unless `config.encryptionKeySecretName` or external secrets supply it. Never change it after install, or stored credentials become unreadable. |
| config.encryptionKeySecretName | string | `nil` | Name of an existing Secret holding the encryption key. Use instead of `config.encryptionKey`. |
| config.encryptionKeySecretKey | string | `encryption-key` | Key in `config.encryptionKeySecretName` holding the encryption key. |
| config.jwtSecret | string | `nil` | Secret used to sign session JWTs. When unset, one is generated on first install and reused on upgrade. Reuse relies on Helm `lookup`, so set it explicitly with tools that render via `helm template`, such as Argo CD. |
| config.jwtSecretSecretName | string | `nil` | Name of an existing Secret holding the JWT secret. Use instead of `config.jwtSecret`. |
| config.jwtSecretSecretKey | string | `jwt-secret` | Key in `config.jwtSecretSecretName` holding the JWT secret. |
| config.postgresql.host | string | `nil` | Hostname of the external Postgres database. Used when `postgresql.enabled` is false. |
| config.postgresql.port | int | `nil` | Port of the external Postgres database. |
| config.postgresql.db | string | `nil` | Database name. |
| config.postgresql.database | string | `nil` | Alias for `config.postgresql.db`, used when `db` is unset. |
| config.postgresql.user | string | `nil` | Database user. |
| config.postgresql.password | string | `nil` | Database password. Ignored when `passwordSecretName` is set. |
| config.postgresql.passwordSecretName | string | `nil` | Name of an existing Secret holding the database password. Use instead of `password`. |
| config.postgresql.passwordSecretKey | string | `postgresql-password` | Key in `passwordSecretName` holding the database password. |
| config.postgresql.ssl_enabled | bool | `nil` | Connect to Postgres over SSL. Sets `POSTGRES_SSL_ENABLED`; set it here rather than in `env`. |
| image.repository | string | `"tryretool/backend"` | Retool backend image repository. |
| image.tag | string | none (required) | Retool version to deploy, e.g. `4.86.0-stable`. Required: the chart does not pick a version for you. |
| image.pullPolicy | string | `"IfNotPresent"` | Image pull policy for Retool containers. |
| image.pullSecrets | list | `nil` | Image pull secrets for Retool pods, e.g. `[{name: my-registry}]`. |
| postgresql.enabled | bool | `true` | Deploy the bundled Postgres subchart and connect Retool to it. Not suitable for production: set to false and configure `config.postgresql` instead. |
| postgresql.ssl_enabled | bool | `false` | Connect to the bundled Postgres over SSL. Sets `POSTGRES_SSL_ENABLED`. |
| postgresql.nameOverride | string | `postgresql` | Override the subchart name used in the Postgres resource names, and so in the host Retool connects to. |
| postgresql.auth.database | string | `"hammerhead_production"` | Database name. |
| postgresql.auth.username | string | `"postgres"` | Database user. With `postgres`, Retool connects with the admin password `postgresql.auth.postgresPassword`. |
| postgresql.auth.password | string | `"retool"` | Password for `postgresql.auth.username`. Not used when the username is `postgres`. |
| postgresql.auth.postgresPassword | string | random | Password for the `postgres` admin user. When unset, a random one is generated on first install; set it so a reinstall keeps working with the existing volume. |
| postgresql.service.port | int | `5432` | Port Retool connects to. Must match the subchart's service port, `postgresql.primary.service.ports.postgresql`. |
| postgresql.image.repository | string | `"postgres"` | Postgres image repository. |
| postgresql.image.tag | string | `"13"` | Postgres image tag. |
| postgresql.postgresqlDataDir | string | `"/data/pgdata"` | Postgres data directory. |
| postgresql.primary.persistence.enabled | bool | `true` | Persist Postgres data in a PersistentVolumeClaim. |
| postgresql.primary.persistence.mountPath | string | `"/data/"` | Mount path of the Postgres volume. |

----------------------------------------------
Autogenerated from chart metadata using [helm-docs v1.14.2](https://github.com/norwoodj/helm-docs/releases/v1.14.2)
