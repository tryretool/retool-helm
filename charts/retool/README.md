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

This table and `values.schema.json` are generated from the comments in [values.yaml](values.yaml). The schema validates every section and rejects keys the chart doesn't know, so a misspelled key fails instead of being silently ignored. To install with values the schema rejects anyway, Helm 3.16 and later can skip it with `--skip-schema-validation`.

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
| initImage.repository | string | `"busybox"` | Utility image for the initContainers that install the nsjail seccomp profile on the host, used by the code executor and JS executor when seccomp is in play. Override it to pull from a private mirror or an air-gapped registry. |
| initImage.tag | string | `"1.37.0"` | Tag of the init image. |
| initImage.digest | string | `""` | Digest to pin a mirrored init image by, e.g. `sha256:...`. |
| commandline.args | list | `[]` | Extra arguments appended to the container args of the Retool backend-image Deployments. |
| env | object | `{}` | Environment variables for Retool containers, as `NAME: value`. A value can also be a map with `value` and/or `valueFrom`. |
| environmentSecrets | list | `[]` | Environment variables populated from Kubernetes Secrets. Each item has `name` and `secretKeyRef` (`name`, `key`). |
| environmentVariables | list | `[]` | Environment variables in Kubernetes `EnvVar` form, for values `env` cannot express. |
| externalSecrets.enabled | bool | `false` | Read env vars from the legacy [kubernetes-external-secrets](https://github.com/godaddy/kubernetes-external-secrets) controller. Deprecated in favour of `externalSecrets.externalSecretsOperator`. |
| externalSecrets.includeConfigSecrets | bool | `false` | Also create the chart's config Secret while external secrets are enabled. It is skipped by default so it can't clobber keys supplied by the external secret. |
| externalSecrets.name | string | `"retool-config"` | Name of the legacy external secret to read env vars from. |
| externalSecrets.secrets | list | `[]` | Additional legacy external secrets to read env vars from. Each item has a `name`. |
| externalSecrets.externalSecretsOperator.enabled | bool | `false` | Read env vars through [External Secrets Operator](https://github.com/external-secrets/external-secrets). |
| externalSecrets.externalSecretsOperator.refreshInterval | string | `"1m"` | How often to re-read secrets from the provider, as a Go duration with a unit (`1m`, `1h`). `0s` fetches once. |
| externalSecrets.externalSecretsOperator.secretStoreRef.name | string | `"aws-secretsmanager"` | Name of the SecretStore to read from. |
| externalSecrets.externalSecretsOperator.secretStoreRef.kind | string | `"SecretStore"` | Kind of the store. |
| externalSecrets.externalSecretsOperator.secretRef | list | `[]` | ExternalSecrets to create, each also added to pod `envFrom`. Each item needs `name` and `path`; `creationPolicy`, `deletionPolicy` and `optional` are optional. |
| externalSecrets.externalSecretsOperator.useLegacyCR | bool | `true` | Create `kubernetes-client.io/v1` (legacy) ExternalSecret resources instead of `external-secrets.io` ones. |
| externalSecrets.externalSecretsOperator.backendType | string | `"secretsManager"` | Backend type for legacy ExternalSecret resources. |
| files | object | `{}` | Legacy. Mounts each key as a file under `/usr/share/retool/config/` from a volume named after the chart, which you supply with `extraVolumes`. |
| deployment.labels | object | `{}` | Labels added to Retool Deployments. |
| deployment.annotations | object | `{}` | Annotations added to Retool Deployments. |
| service.type | string | `"ClusterIP"` | Service type for the Retool backend. |
| service.externalPort | int | `3000` | Service port. |
| service.internalPort | int | `3000` | Container port the backend listens on and the Service targets. |
| service.clusterIP | string | `nil` | Fixed cluster IP. Only used with `type: ClusterIP`. |
| service.nodePort | int | `nil` | Fixed node port. Only used with `type: NodePort`. |
| service.externalIPs | list | `nil` | External IPs for the Service, e.g. `[192.168.0.1]`. |
| service.loadBalancerIP | string | `nil` | Requested load balancer IP. Only used with `type: LoadBalancer`. |
| service.loadBalancerSourceRanges | list | `nil` | CIDRs allowed to reach the load balancer, where the provider supports it. |
| service.portName | string | `nil` | Name for the Service port. |
| service.annotations | object | `{}` | Annotations added to the Service. |
| service.labels | object | `{}` | Labels added to the Service. |
| service.selector | object | `{}` | Extra selector labels for the Service. |
| ingress.enabled | bool | `true` | Create an Ingress for Retool. |
| ingress.ingressClassName | string | `nil` | IngressClass to use. Applies on Kubernetes 1.18 and later. |
| ingress.labels | object | `{}` | Labels added to the Ingress. |
| ingress.annotations | object | `{}` | Annotations added to the Ingress. |
| ingress.hostName | string | `nil` | Single host to route to Retool at `/`. When set, `hosts` is ignored. |
| ingress.hosts | list | `nil` | Hosts to route. Each item has `host`, `paths` (each with a `path`) and optionally `extraPaths`, raw path entries placed first. |
| ingress.tls | list | `nil` | TLS configuration for the Ingress, in Kubernetes `IngressTLS` form. |
| ingress.pathType | string | `"ImplementationSpecific"` | Path type for the Retool paths. Set to null to omit it. |
| httpRoute.enabled | bool | `false` | Create a Gateway API HTTPRoute for Retool, as an alternative to `ingress`. Requires a Gateway API implementation (e.g. GKE Gateway, Istio, Envoy Gateway, NGINX Gateway Fabric). |
| httpRoute.labels | object | `{}` | Labels added to the HTTPRoute. |
| httpRoute.annotations | object | `{}` | Annotations added to the HTTPRoute. |
| httpRoute.parentRefs | list | `nil` | Gateways the route attaches to, in Gateway API `ParentReference` form. |
| httpRoute.hostnames | list | `nil` | Hostnames the route matches. |
| httpRoute.rules | list | `nil` | Full HTTPRoute rules. When unset, a catch-all rule routes all traffic to the Retool backend. |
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
| serviceAccount.create | bool | `true` | Create a ServiceAccount for Retool. |
| serviceAccount.name | string | the full name if `create` is true, otherwise `default` | ServiceAccount to use. When `create` is true and this is unset, a name is generated from the full name. When `create` is false, it must already exist. |
| serviceAccount.annotations | object | `{}` | Annotations added to the ServiceAccount, e.g. for IRSA or Workload Identity. |
| serviceAccount.labels | object | `{}` | Labels added to the ServiceAccount. |
| serviceAccount.automountToken | bool | `false` | Mount the token of the created ServiceAccount into pods that use it. |
| networkPolicy.blockCloudMetadataEgress | bool | null: on when blob storage is keyless (no static credential set), off otherwise | Block backend egress to the cloud metadata endpoint (169.254.169.254). `true`/`false` force it on or off. |
| networkPolicy.blockedRanges | list | `[]` | Additional IPv4 CIDRs to deny in backend egress, e.g. private ranges user-defined requests should not reach. |
| networkPolicy.blockedRanges6 | list | `[]` | IPv6 CIDRs to deny in backend egress. Empty leaves IPv6 egress fully allowed. |
| livenessProbe.enabled | bool | `true` | Enable the liveness probe on the backend, workflows backend, workflow worker and code executor pods. The dbconnector always has one. |
| livenessProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| livenessProbe.host | string | the Pod IP | Host the probe connects to. On IPv6-primary or dual-stack clusters, set `127.0.0.1` so the kubelet probes the IPv4 loopback; some services (e.g. the code executor) listen on IPv4 only. |
| livenessProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| livenessProbe.initialDelaySeconds | int | `30` | Seconds after container start before the first probe. |
| livenessProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| livenessProbe.periodSeconds | int | `10` | Seconds between probes. Only the backend uses it; the other pods use the Kubernetes default. |
| livenessProbe.failureThreshold | int | `3` | Consecutive failures before the container is restarted. |
| readinessProbe.enabled | bool | `true` | Enable the readiness probe on the backend, workflows backend, workflow worker and code executor pods. The dbconnector always has one. |
| readinessProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| readinessProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| readinessProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| readinessProbe.initialDelaySeconds | int | `30` | Seconds after container start before the first probe. |
| readinessProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| readinessProbe.periodSeconds | int | `10` | Seconds between probes. |
| readinessProbe.successThreshold | int | `5` | Consecutive successes before the pod is marked ready. |
| preStopHook.enabled | bool | `true` | Sleep 30 seconds before the backend container stops, so load balancers stop sending it traffic first. |
| startupProbe.enabled | bool | `true` | Enable the backend startup probe. |
| startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. With the defaults, the backend has 5 minutes to start. `0` uses the Kubernetes default. |
| extraContainers | string | `nil` | Extra containers added to the Retool pods, as a YAML string holding a list of container specs. |
| extraVolumeMounts | list | `[]` | Extra volume mounts added to the Retool containers, in Kubernetes `VolumeMount` form. |
| extraVolumes | list | `[]` | Extra volumes added to the Retool pods, in Kubernetes `Volume` form. |
| resources | object | `{"limits":{"cpu":"4096m","memory":"8192Mi"},"requests":{"cpu":"2048m","memory":"4096Mi"}}` | Resources for the backend, jobs-runner, dbconnector and workflows backend pods. Also the default for the workflow and agent workers, git server and app serving layer when they don't set their own. |
| priorityClassName | string | `""` | PriorityClass for the Retool pods. Empty uses the cluster default. |
| affinity | object | `{"podAntiAffinity":{"preferredDuringSchedulingIgnoredDuringExecution":[{"podAffinityTerm":{"labelSelector":{"matchExpressions":[{"key":"app.kubernetes.io/name","operator":"In","values":["retool"]}]},"topologyKey":"kubernetes.io/hostname"},"weight":100}]}}` | Affinity for the backend, jobs-runner, dbconnector, workflows backend, multiplayer and MCP pods, and the default for the workflow and agent workers, git server and app serving layer. The default prefers spreading Retool pods across nodes. The code executor uses `codeExecutor.affinity` instead. |
| tolerations | list | `[]` | Tolerations for all Retool pods, including the code executor and telemetry. Also the default for the JS executor, agent sandbox and AppArmor installer when they don't set their own. |
| topologySpreadConstraints | list | `[]` | Topology spread constraints for the backend, workflows backend, workflow and agent workers, and code executor. Each component spreads its own pods. |
| nodeSelector | object | `{"kubernetes.io/arch":"amd64"}` | Node selector for all Retool pods, including the code executor and telemetry. Also the default for the JS executor, agent sandbox and AppArmor installer when they don't set their own. |
| podAnnotations | object | `{}` | Annotations added to the Retool pods. |
| revisionHistoryLimit | int | `3` | Number of old ReplicaSets to keep for rollbacks. |
| podDisruptionBudget | object | `{}` | PodDisruptionBudget spec for each Retool deployment except the jobs-runner, multiplayer, MCP and telemetry, with `minAvailable` or `maxUnavailable` as a pod count (`1`) or a percentage (`"50%"`). Empty creates none. |
| podLabels | object | `{}` | Labels added to the Retool pods. |
| replicaCount | int | `2` | Number of backend replicas. With more than 1, a separate jobs-runner pod is also deployed. |
| jobRunner.enabled | bool | `false` | Deploy a separate jobs-runner pod even when `replicaCount` is 1. With a `replicaCount` above 1, it is always deployed. |
| jobRunner.resources | object | `{"limits":{"cpu":"2000m","memory":"4096Mi"},"requests":{"cpu":"1000m","memory":"2048Mi"}}` | Resources for the jobs-runner pod. Set to `null` to use the top-level `resources`. |
| jobRunner.annotations | object | `{}` | Extra annotations for the jobs-runner pod. |
| jobRunner.labels | object | `{}` | Extra labels for the jobs-runner pod. |
| jobRunner.startupProbe.enabled | bool | `true` | Enable the jobs-runner startup probe. |
| jobRunner.startupProbe.path | string | `"/api/checkJobsRunnerHealth"` | HTTP path the probe requests. |
| jobRunner.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| jobRunner.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| jobRunner.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| jobRunner.startupProbe.timeoutSeconds | int | `3` | Seconds before the probe times out. |
| jobRunner.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| jobRunner.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| jobRunner.startupProbe.failureThreshold | int | `18` | Consecutive failures before the container is restarted. With the defaults, the jobs runner has 3 minutes to start. |
| backend.annotations | object | `{}` | Extra annotations for the main backend, workflow backend, dbconnector and worker pods. |
| backend.labels | object | `{}` | Extra labels for the main backend pods. |
| backend.terminationGracePeriodSeconds | int | `391` | Seconds Kubernetes waits for a main backend pod to stop before killing it, so running queries can finish. The default is 6 minutes 31 seconds. |
| ui.annotations | object | `{}` | Extra annotations for the main backend pods, which also serve the Retool UI. |
| ui.labels | object | `{}` | Extra labels for the main backend pods, which also serve the Retool UI. |
| workflows.enabled | bool | `true` on Retool 3.6.11 and later | Deploy Retool Workflows: the workflow backend and worker pods. Leave empty to enable them on Retool 3.6.11 and later. `agents.enabled` turns them on regardless. |
| workflows.worker.replicaCount | int | `1` | Number of workflow worker pods. |
| workflows.worker.postgresPoolMaxSize | int | `100` | Maximum size of the connection pool workflow workers use for resource queries. |
| workflows.worker.startupProbe.enabled | bool | `true` | Add a startup probe to the workflow worker container. |
| workflows.worker.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the workflow worker startup probe requests. |
| workflows.worker.startupProbe.initialDelaySeconds | int | `0` | Seconds to wait before the first workflow worker startup probe. |
| workflows.worker.startupProbe.timeoutSeconds | int | `10` | Seconds after which a workflow worker startup probe times out. |
| workflows.worker.startupProbe.periodSeconds | int | `10` | Seconds between workflow worker startup probes. |
| workflows.worker.startupProbe.successThreshold | int | `1` | Consecutive successes for the workflow worker startup probe to pass. |
| workflows.worker.startupProbe.failureThreshold | int | `30` | Consecutive failures after which the workflow worker container is restarted. |
| workflows.backend.replicaCount | int | `1` | Number of workflow backend pods. |
| workflows.backend.postgresPoolMaxSize | int | `100` | Maximum size of the connection pool workflow backends use for resource queries. |
| workflows.backend.resources | object | top-level `resources` | Resources for the workflow backend. Empty uses the top-level `resources`. |
| workflows.backend.startupProbe.enabled | bool | `true` | Add a startup probe to the workflow backend container. |
| workflows.backend.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the workflow backend startup probe requests. |
| workflows.backend.startupProbe.host | string | `nil` | Host the workflow backend startup probe connects to. Empty uses the pod IP. |
| workflows.backend.startupProbe.scheme | string | `HTTP` | Scheme of the workflow backend startup probe, `HTTP` or `HTTPS`. |
| workflows.backend.startupProbe.initialDelaySeconds | int | `0` | Seconds to wait before the first workflow backend startup probe. |
| workflows.backend.startupProbe.timeoutSeconds | int | `10` | Seconds after which a workflow backend startup probe times out. |
| workflows.backend.startupProbe.periodSeconds | int | `10` | Seconds between workflow backend startup probes. |
| workflows.backend.startupProbe.successThreshold | int | `1` | Consecutive successes for the workflow backend startup probe to pass. |
| workflows.backend.startupProbe.failureThreshold | int | `30` | Consecutive failures after which the workflow backend container is restarted. |
| workflows.dbConnectorTimeout | int | `config.dbConnectorTimeout`, else `5400000` | Query timeout in milliseconds for the workflow backend and worker pods. Empty uses `config.dbConnectorTimeout`. |
| workflows.annotations | object | `{}` | Annotations for workflow worker pods. |
| workflows.labels | object | `{}` | Labels for workflow worker and workflow backend pods. |
| workflows.config.nodeOptions | string | `--max_old_space_size=1024` | Node.js options for workflow workers, e.g. to raise the heap size limit. |
| workflows.config.otelCollector.enabled | bool | `false` | Send workflow worker Temporal metrics to an OpenTelemetry Collector. |
| workflows.config.otelCollector.endpoint | string | `http://$(HOST_IP):4317` | OTLP endpoint of the OpenTelemetry Collector. Empty uses port 4317 on the node's IP. |
| workflows.config.environmentVariables | list | `nil` | Extra environment variables for workflow worker containers only. |
| workflows.resources | object | `{"limits":{"cpu":"2000m","memory":"8192Mi"},"requests":{"cpu":"1000m","memory":"2048Mi"}}` | Resources for the workflow worker. Set `workflows.backend.resources` for the workflow backend. |
| dbconnector.enabled | bool | `false` | Deploy a standalone dbconnector. When enabled, dbconnector pods run resource queries for the main backend and workflow backend pods, which otherwise run them themselves. |
| dbconnector.java.enabled | bool | `true` | Run Retool's Java dbconnector. Applies whether or not `dbconnector.enabled` is true. |
| dbconnector.java.port | int | `3007` | Port the Java dbconnector listens on. |
| dbconnector.replicas | int | `1` | Number of dbconnector pods. |
| dbconnector.terminationGracePeriodSeconds | int | `391` | Seconds Kubernetes waits for a dbconnector pod to stop before killing it. A longer period lets long-running queries finish during updates, but makes updates slower. `0` uses the Kubernetes default. |
| dbconnector.resources | object | the top-level `resources` | Resources for the dbconnector pods. |
| dbconnector.config.nodeOptions | string | `"--max_old_space_size=1024"` | `NODE_OPTIONS` for the dbconnector pods, e.g. to set the Node.js heap size. |
| dbconnector.config.postgresPoolMaxSize | int | `100` | Maximum number of connections in each dbconnector pod's Postgres pool. |
| dbconnector.config.httpAgentMaxSockets | int | `1000` | Maximum number of concurrent outgoing HTTP connections per dbconnector pod. |
| dbconnector.port | int | `3002` | Port the dbconnector listens on, used for both its pods and its Service. |
| dbconnector.startupProbe.enabled | bool | `true` | Enable the dbconnector startup probe. |
| dbconnector.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| dbconnector.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| dbconnector.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| dbconnector.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| dbconnector.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| dbconnector.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| dbconnector.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| dbconnector.startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. With the defaults, the dbconnector has 5 minutes to start. |
| multiplayer.enabled | bool | `false` | Deploy Retool's multiplayer editing service. Experimental: not ready for production use, so check with Retool before enabling it. |
| multiplayer.replicaCount | int | `1` | Number of multiplayer pods. |
| multiplayer.resources | object | `{"limits":{"memory":"2048Mi"},"requests":{"cpu":"200m","memory":"256Mi"}}` | Resources for the multiplayer pods. |
| multiplayer.environmentVariables | object | `nil` | Extra environment variables for the multiplayer pods, as a map of name to value. |
| multiplayer.annotations | object | `{}` | Extra annotations for the multiplayer pods. |
| multiplayer.labels | object | `{}` | Extra labels for the multiplayer pods. |
| multiplayer.startupProbe.enabled | bool | `true` | Enable the multiplayer startup probe. |
| multiplayer.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| multiplayer.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| multiplayer.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| multiplayer.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| multiplayer.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| multiplayer.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| multiplayer.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| multiplayer.startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. With the defaults, multiplayer has 5 minutes to start. |
| multiplayer.ingress.enabled | bool | `true` | Add `multiplayer.ingress.paths` to the chart's Ingress. Only applies when `multiplayer.enabled` is true. |
| multiplayer.ingress.paths | list | `[{"path":"/api/multiplayer","port":80}]` | Ingress paths routed to the multiplayer Service. Each entry takes a `path`, the Service `port` and an optional `pathType` (default `ImplementationSpecific`). |
| multiplayer.httpRoute.enabled | bool | `true` | Add `multiplayer.httpRoute.rules` to the chart's HTTPRoute. Only applies when `multiplayer.enabled` is true. |
| multiplayer.httpRoute.rules | list | `[{"path":"/api/multiplayer","port":80}]` | HTTPRoute rules routed to the multiplayer Service. Each entry takes a `path`, the Service `port` and an optional `pathType` (default `PathPrefix`). |
| multiplayer.service.externalPort | int | `80` | Port the multiplayer Service exposes. |
| multiplayer.service.internalPort | int | `3001` | Port on the multiplayer pods the Service targets, as a number or a port name. |
| multiplayer.service.annotations | object | `{}` | Extra annotations for the multiplayer Service. |
| multiplayer.service.labels | object | `{}` | Extra labels for the multiplayer Service. |
| mcp.enabled | bool | `false` | Deploy the MCP server. |
| mcp.test.publicUrl | string | `""` | Public Retool origin checked by the `helm test` Job, e.g. `https://retool.example.com`. Empty adds no test hook. |
| mcp.test.image | string | `"python:3.12-alpine"` | Image for the `helm test` Job. It needs Python 3 with the standard library; `image.pullSecrets` apply. |
| mcp.test.imagePullPolicy | string | `"IfNotPresent"` | Image pull policy for the `helm test` Job. |
| mcp.replicaCount | int | `1` | Number of MCP server replicas. |
| mcp.annotations | object | `{}` | Annotations added to MCP server pods. |
| mcp.labels | object | `{}` | Labels added to MCP server pods. |
| mcp.startupProbe.enabled | bool | `true` | Enable the MCP server startup probe. |
| mcp.startupProbe.path | string | `"/healthcheck"` | HTTP path the probe requests. |
| mcp.startupProbe.host | string | the Pod IP | Host the probe connects to. |
| mcp.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| mcp.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| mcp.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| mcp.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| mcp.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| mcp.startupProbe.failureThreshold | int | `18` | Consecutive failures before the container is restarted. With the defaults, the MCP server has 3 minutes to start. |
| mcp.environmentVariables | list | `[]` | Extra environment variables for the MCP server, including `valueFrom` entries. Use for settings not exposed under `mcp.config`. |
| mcp.config | object | all settings unset | MCP server settings, translated to environment variables. Also accepts `maxTransportSessions`, `sessionIdleTimeoutMs`, `sessionSweepIntervalMs` and `sessionGaugeEmitIntervalMs`; the MCP server's defaults apply when they are unset. |
| mcp.config.retoolBackendUrl | string | the release's internal Retool Service, `http://<fullname>.<namespace>.svc.<clusterDomain>:<service.externalPort>` | Internal URL the MCP server uses to call the Retool backend. |
| mcp.config.retoolGitServerUrl | string | the split git-server Service when `rr.gitServer.separate.enabled` is true, otherwise `retoolBackendUrl` | URL the MCP server uses for git-server API calls. |
| mcp.config.mcpServiceExternalUrl | string | `nil` | Public Retool origin for client-facing upload URLs, used when the request Host header is insufficient. Do not include `/mcp`. Without a scheme, `https://` is assumed. |
| mcp.config.retoolUrl | string | `nil` | Deprecated alias for `mcpServiceExternalUrl`. |
| mcp.config.oauthMainDomain | string | `env.BASE_DOMAIN` | Public Retool host serving OAuth metadata and `/api/oauth2/*`. URL-shaped values are accepted with the scheme removed. |
| mcp.config.oauthIntrospectionAuthTokenSecretName | string | a token generated in the chart's Secret, when chart-owned secrets are enabled | Name of an existing Secret holding the OAuth introspection token shared by the MCP server and the backend. |
| mcp.config.oauthIntrospectionAuthTokenSecretKey | string | `oauthIntrospectionAuthToken` | Key in `oauthIntrospectionAuthTokenSecretName` holding the token. |
| mcp.config.oauthIntrospectionAuthToken | string | `nil` | Literal OAuth introspection token, for development only. Prefer `oauthIntrospectionAuthTokenSecretName`. |
| mcp.config.agentSandboxJwtPrivateKeySecretName | string | `rr.agentSandbox.externalSecret.name` when the agent sandbox is enabled | Name of an existing Secret holding the private key used to sign agent sandbox requests. |
| mcp.config.agentSandboxJwtPrivateKeySecretKey | string | `jwt-private-key` | Key in `agentSandboxJwtPrivateKeySecretName` holding the private key. |
| mcp.config.agentSandboxJwtPrivateKey | string | `rr.agentSandbox.jwtPrivateKey` when the agent sandbox is enabled | Literal agent sandbox private key, for development only. Prefer `agentSandboxJwtPrivateKeySecretName`. |
| mcp.config.nodeOptions | string | `nil` | Node.js options for the MCP server process, e.g. `--max_old_space_size=1024`. |
| mcp.config.enabledToolsets | list | all available toolsets | Toolsets the MCP server enables. |
| mcp.resources | object | `{"limits":{"memory":"4096Mi"},"requests":{"cpu":"200m","memory":"256Mi"}}` | Resources for the MCP server. |
| mcp.backendMetadata.service.enabled | bool | `true` | Create the backend API Service used for OAuth authorization-server discovery in `direct` routing mode. |
| mcp.backendMetadata.service.portName | string | `"http-api"` | Name of the backend API Service port. |
| mcp.backendMetadata.service.externalPort | int | `3001` | Backend API Service port. |
| mcp.backendMetadata.service.internalPort | int | `3001` | Container port number or name the backend API Service targets. |
| mcp.backendMetadata.service.annotations | object | `{}` | Annotations added to the backend API Service. |
| mcp.backendMetadata.service.labels | object | `{}` | Labels added to the backend API Service. |
| mcp.routing.mode | string | `"direct"` | How public MCP and OAuth discovery requests are routed: `direct` (dedicated routes, works with every Retool version) or `backendRelay` (through the main Retool Service, Retool 4.0.7+). |
| mcp.ingress.enabled | bool | added in `direct` mode | Add the MCP paths to the chart's Ingress. Empty adds them in `direct` mode only; `false` leaves them to an external Ingress; `true` conflicts with `backendRelay`. |
| mcp.ingress.paths | list | `[{"path":"/.well-known/oauth-authorization-server","pathType":"ImplementationSpecific","target":"backendInternal"},{"path":"/.well-known/oauth-protected-resource","pathType":"ImplementationSpecific"},{"path":"/mcp","pathType":"Prefix"}]` | MCP paths added to the chart's Ingress in `direct` mode. |
| mcp.httpRoute.enabled | bool | added in `direct` mode | Add the MCP rules to the chart's HTTPRoute. Empty adds them in `direct` mode only; `false` leaves them to an external HTTPRoute; `true` conflicts with `backendRelay`. |
| mcp.httpRoute.rules | list | `[{"path":"/.well-known/oauth-authorization-server","pathType":"Exact","target":"backendInternal"},{"path":"/.well-known/oauth-protected-resource","pathType":"Exact"},{"path":"/mcp"}]` | MCP rules added to the chart's HTTPRoute in `direct` mode. |
| mcp.service.externalPort | int | `4010` | MCP Service port. |
| mcp.service.internalPort | int | `4010` | Container port the MCP server listens on and the Service targets. |
| mcp.service.annotations | object | `{}` | Annotations added to the MCP Service. |
| mcp.service.labels | object | `{}` | Labels added to the MCP Service. |
| codeExecutor.enabled | bool | `workflows.enabled` | Deploy the code executor. Empty follows `workflows.enabled`; `true` deploys it also without workflows; `false` never deploys it, and fails while workflows are enabled. |
| codeExecutor.image.repository | string | `"tryretool/code-executor-service"` | Code executor image repository. |
| codeExecutor.image.tag | string | `image.tag` | Code executor image tag. Override only for a one-off or patched build. |
| codeExecutor.replicaCount | int | `1` | Number of code executor pods. |
| codeExecutor.terminationGracePeriodSeconds | int | `391` | Seconds the code executor gets to finish in-flight requests before it is killed. |
| codeExecutor.annotations | object | `{}` | Annotations for code executor pods. |
| codeExecutor.labels | object | `{}` | Labels for code executor pods. |
| codeExecutor.startupProbe.enabled | bool | `true` | Add a startup probe to the code executor container. |
| codeExecutor.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the code executor startup probe requests. |
| codeExecutor.startupProbe.initialDelaySeconds | int | `0` | Seconds to wait before the first code executor startup probe. |
| codeExecutor.startupProbe.timeoutSeconds | int | `10` | Seconds after which a code executor startup probe times out. |
| codeExecutor.startupProbe.periodSeconds | int | `10` | Seconds between code executor startup probes. |
| codeExecutor.startupProbe.successThreshold | int | `1` | Consecutive successes for the code executor startup probe to pass. |
| codeExecutor.startupProbe.failureThreshold | int | `30` | Consecutive failures after which the code executor container is restarted. |
| codeExecutor.config.nodeOptions | string | `--max_old_space_size=1024` | Node.js options for the code executor, e.g. to raise the heap size limit. |
| codeExecutor.volumes | list | `[]` | Extra volumes for code executor pods. |
| codeExecutor.volumeMounts | list | `[]` | Extra volume mounts for the code executor container. |
| codeExecutor.affinity | object | `{}` | Affinity and anti-affinity rules for code executor pods. |
| codeExecutor.resources | object | `{"limits":{"cpu":"2000m","memory":"2048Mi"},"requests":{"cpu":"1000m","memory":"1024Mi"}}` | Resources for the code executor. |
| codeExecutor.useSeccompProfile | bool | `false` | Run the code executor with a seccomp profile instead of as a privileged container. Requires Kubernetes 1.33 or later. Ignored when `codeExecutor.securityContext` is set. |
| codeExecutor.seccompLocalhostProfile | string | `"profiles/nsjail-seccomp.json"` | Path of the seccomp profile, relative to the kubelet's seccomp directory, that `useSeccompProfile` installs and uses. |
| codeExecutor.securityContext | object | `nil` | Security context for the code executor container, used as is. Overrides both the privileged default and `useSeccompProfile`. |
| codeExecutor.appArmorProfileInstaller | bool | `false` | Install AppArmor profiles for nsjail: `false`, `true` or `ubuntu` for Ubuntu/Debian nodes, or `cos` for GKE Container-Optimized OS nodes. |
| codeExecutor.appArmorInstallerImage | string | `busybox:1.37` | Image for the AppArmor profile installer DaemonSet. It needs a shell, `cp` and `nsenter`. |
| codeExecutor.appArmorInstaller.nodeSelector | object | `{}` | Node selector for the AppArmor installer pods. Empty uses the top-level `nodeSelector`. |
| codeExecutor.appArmorInstaller.tolerations | list | `[]` | Tolerations for the AppArmor installer pods. Empty uses the top-level `tolerations`. |
| codeExecutor.appArmorInstaller.annotations | object | `{}` | Annotations for the AppArmor installer pods, e.g. `sidecar.istio.io/inject: "false"`. |
| codeExecutor.appArmorInstaller.resources | object | `{"limits":{"cpu":"100m","memory":"128Mi"},"requests":{"cpu":"10m","memory":"32Mi"}}` | Resources for the privileged init container that loads the AppArmor profiles. |
| rr.enabled | bool | `false` | Master switch for the RR stack. Turns on `rr.jsExecutor`, `rr.agent`, `rr.agentSandbox` and `rr.gitServer`, except those whose own `enabled` is set. |
| rr.jsExecutor.enabled | bool | `rr.enabled` | Deploy the JS executor. Leave empty to follow `rr.enabled`. |
| rr.jsExecutor.image.repository | string | `"tryretool/js-executor-service"` | JS executor image repository. |
| rr.jsExecutor.image.tag | string | `image.tag` | JS executor image tag. |
| rr.jsExecutor.image.pullPolicy | string | `"IfNotPresent"` | Image pull policy for the JS executor. Empty uses `image.pullPolicy`. |
| rr.jsExecutor.requireNetAdminAndInstallIptables | bool | `true` below 4.58.0, `false` from 4.58.0 | Grant the JS executor `NET_ADMIN` and `NET_RAW` and install the iptables rules that isolate sandbox network access. Leave empty to decide by version: granted below 4.58.0 and for non-semver tags, dropped from 4.58.0. |
| rr.jsExecutor.replicaCount | int | `1` | Number of JS executor replicas. Ignored when `rr.jsExecutor.autoscaling.enabled` is true. |
| rr.jsExecutor.autoscaling.enabled | bool | `false` | Create a HorizontalPodAutoscaler for the JS executor. It then controls the replica count instead of `rr.jsExecutor.replicaCount`. |
| rr.jsExecutor.autoscaling.minReplicas | int | `1` | Minimum number of JS executor replicas. |
| rr.jsExecutor.autoscaling.maxReplicas | int | `10` | Maximum number of JS executor replicas. |
| rr.jsExecutor.autoscaling.targetCPUUtilizationPercentage | int | `70` | Target average CPU utilization, as a percentage of the CPU request. Set to `0` or `null` to not scale on CPU. |
| rr.jsExecutor.autoscaling.targetMemoryUtilizationPercentage | int | `70` | Target average memory utilization, as a percentage of the memory request. Set to `0` or `null` to not scale on memory. |
| rr.jsExecutor.autoscaling.behavior | object | `nil` | Scaling behavior (stabilization windows and policies), in `HorizontalPodAutoscalerBehavior` form. |
| rr.jsExecutor.terminationGracePeriodSeconds | int | `391` | Seconds the JS executor has to finish in-flight executions when it is stopped. |
| rr.jsExecutor.seccompLocalhostProfile | string | `"profiles/nsjail-seccomp.json"` | Path of the nsjail seccomp profile, relative to the kubelet seccomp directory. An init container installs the profile there on each node. |
| rr.jsExecutor.env | object | `{}` | Environment variables for the JS executor, as `NAME: value`. A value can also be a map with `value` and/or `valueFrom`. The top-level `env` is not applied to the JS executor. |
| rr.jsExecutor.environmentSecrets | list | `[]` | Environment variables for the JS executor populated from Kubernetes Secrets. Each item has `name` and `secretKeyRef` (`name`, `key`). The top-level `environmentSecrets` is not applied to the JS executor. |
| rr.jsExecutor.environmentVariables | list | `[]` | Environment variables for the JS executor in Kubernetes `EnvVar` form. The top-level `environmentVariables` is not applied to the JS executor. |
| rr.jsExecutor.annotations | object | `{}` | Annotations added to JS executor pods. |
| rr.jsExecutor.labels | object | `{}` | Labels added to JS executor pods. |
| rr.jsExecutor.startupProbe.enabled | bool | `true` | Enable the JS executor startup probe. |
| rr.jsExecutor.startupProbe.path | string | `"/api/health"` | HTTP path the probe requests. |
| rr.jsExecutor.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| rr.jsExecutor.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| rr.jsExecutor.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| rr.jsExecutor.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| rr.jsExecutor.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| rr.jsExecutor.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| rr.jsExecutor.startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. With the defaults, the JS executor has 5 minutes to start. |
| rr.jsExecutor.volumes | list | `{}` | Extra volumes added to JS executor pods. |
| rr.jsExecutor.volumeMounts | list | `{}` | Extra volume mounts added to the JS executor container. |
| rr.jsExecutor.affinity | object | `{}` | Affinity for JS executor pods. Does not fall back to the top-level `affinity`. |
| rr.jsExecutor.nodeSelector | object | `{}` | Node selector for JS executor pods. Empty uses the top-level `nodeSelector`. |
| rr.jsExecutor.tolerations | list | `[]` | Tolerations for JS executor pods. Empty uses the top-level `tolerations`. |
| rr.jsExecutor.resources | object | `{"limits":{"cpu":"2","memory":"6Gi"},"requests":{"cpu":"2","memory":"6Gi"}}` | Resources for the JS executor pods. |
| rr.agent.enabled | bool | `rr.enabled` | Deploy the RR agent worker. Leave empty to follow `rr.enabled`. |
| rr.agent.labels | object | `{}` | Labels added to RR agent worker pods. |
| rr.agent.config | object | `{}` | RR agent worker settings: `nodeOptions` sets `NODE_OPTIONS` (default `--max_old_space_size=1024`), `otelCollector` (`enabled`, `endpoint`) exports Temporal metrics to an OpenTelemetry Collector, and `environmentVariables` adds env vars in `EnvVar` form. |
| rr.agent.annotations | object | `{}` | Annotations added to RR agent worker pods. |
| rr.agent.worker.replicaCount | int | `1` | Number of RR agent worker replicas. |
| rr.agent.worker.startupProbe.enabled | bool | `true` | Enable the RR agent worker startup probe. |
| rr.agent.worker.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| rr.agent.worker.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| rr.agent.worker.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| rr.agent.worker.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| rr.agent.worker.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| rr.agent.worker.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| rr.agent.worker.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| rr.agent.worker.startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. With the defaults, the worker has 5 minutes to start. |
| rr.agent.worker.resources | object | `{"limits":{"cpu":"2000m","memory":"4096Mi"},"requests":{"cpu":"1000m","memory":"2048Mi"}}` | Resources for the RR agent worker pods. |
| rr.agentSandbox.enabled | bool | `rr.enabled` | Deploy the agent sandbox, which runs code for AI agents in isolated, short-lived sandbox pods. Leave empty to follow `rr.enabled`. |
| rr.agentSandbox.image.repository | string | `"tryretool/agent-sandbox-service"` | Agent sandbox image repository, used by the controller, the proxy and the sandbox pods. |
| rr.agentSandbox.image.tag | string | `image.tag` | Agent sandbox image tag. |
| rr.agentSandbox.image.pullPolicy | string | `"IfNotPresent"` | Image pull policy for the agent sandbox controller, proxy and image prepuller. |
| rr.agentSandbox.initImage.repository | string | `"busybox"` | Small utility image for the agent sandbox image prepuller and node installer. |
| rr.agentSandbox.initImage.tag | string | `"1.37.0"` | Utility image tag. |
| rr.agentSandbox.initImage.digest | string | `""` | Manifest list digest to pin the utility image to, recommended in production. Leave empty where images are preloaded onto nodes: containerd 2.0 can't resolve digests for those. |
| rr.agentSandbox.hostNetwork | bool | `true` | Run the agent sandbox DaemonSets (image prepuller, node installer and device plugin) on the host network. |
| rr.agentSandbox.annotations | object | `{}` | Annotations added to the agent sandbox controller and proxy pods. |
| rr.agentSandbox.labels | object | `{}` | Labels added to the agent sandbox controller and proxy pods. |
| rr.agentSandbox.externalSecret.name | string | `""` | Existing Secret with the keys `jwt-public-key`, `jwt-private-key` and `encryption-key`. When set, the chart creates no Secret of its own; plaintext values set below still take precedence. |
| rr.agentSandbox.jwtPublicKey | string | `""` | ES256 public key that verifies sandbox tokens. Required when the agent sandbox is enabled, unless `externalSecret.name` is set. |
| rr.agentSandbox.jwtPrivateKey | string | `""` | ES256 private key Retool signs sandbox tokens with. Required when the agent sandbox is enabled, unless `externalSecret.name` is set. |
| rr.agentSandbox.encryptionKey | string | `""` | 64 hex characters (not base64), e.g. from `openssl rand -hex 32`. The proxy and the Retool backend derive the sandbox asset token key from it. Required when the agent sandbox is enabled, unless `externalSecret.name` is set. |
| rr.agentSandbox.apiSecret | string | `""` | Optional secret for the agent sandbox admin and test endpoints, stored in the chart's Secret as `api-secret`. |
| rr.agentSandbox.postgres.url | string | `""` | Option 1: plaintext Postgres DSN, e.g. `postgres://user:password@host:5432/db`. |
| rr.agentSandbox.postgres.host | string | `""` | Option 2: Postgres host. Also requires `user`, `database`, and `password` or `passwordSecretName`. |
| rr.agentSandbox.postgres.port | int | `5432` | Option 2: Postgres port. |
| rr.agentSandbox.postgres.database | string | `""` | Option 2: Postgres database. |
| rr.agentSandbox.postgres.user | string | `""` | Option 2: Postgres user. |
| rr.agentSandbox.postgres.password | string | `""` | Option 2: Postgres password. Use `passwordSecretName` instead to read it from a Secret. |
| rr.agentSandbox.postgres.passwordSecretName | string | `""` | Existing Secret holding the Postgres password, for option 2, or for option 3 when the DSN omits the password. |
| rr.agentSandbox.postgres.passwordSecretKey | string | `"password"` | Key in `passwordSecretName` holding the password. |
| rr.agentSandbox.postgres.urlSecretName | string | `""` | Option 3: existing Secret holding the Postgres DSN. |
| rr.agentSandbox.postgres.urlSecretKey | string | `"postgres-url"` | Key in `urlSecretName` holding the DSN. |
| rr.agentSandbox.postgres.schema | string | `"agent_executor"` | Postgres schema for the agent sandbox state. |
| rr.agentSandbox.postgres.poolMax | int | `10` | Maximum Postgres connections per controller and proxy pod. |
| rr.agentSandbox.postgres.sweeperIntervalMs | int | `60000` | Milliseconds between sweeps of expired state rows. |
| rr.agentSandbox.sandboxNetwork.enabled | bool | `true` | Give sandboxes isolated outbound network access, filtered at L7 by the agent sandbox proxy. |
| rr.agentSandbox.sandboxNetwork.devicePlugin | bool | `true` | Request `/dev/net/tun` for sandbox pods from the smarter-device-manager device plugin instead of mounting it from the host. Requires the device plugin on every node (see `deployDaemonSet`). |
| rr.agentSandbox.sandboxNetwork.deployDaemonSet | bool | `true` | Deploy the smarter-device-manager DaemonSet from this release. Set to false when another release or process already runs it; only one may run per node. |
| rr.agentSandbox.sandboxNetwork.httpProxy | string | the in-cluster agent sandbox proxy Service | HTTP proxy sandboxes send their egress through. |
| rr.agentSandbox.devicePlugin.image.repository | string | `"ghcr.io/smarter-project/smarter-device-manager"` | smarter-device-manager image repository. |
| rr.agentSandbox.devicePlugin.image.tag | string | `"v1.20.12"` | smarter-device-manager image tag. |
| rr.agentSandbox.devicePlugin.maxDevices | int | `130` | Number of `/dev/net/tun` device slots to register per node. Set it to at least `controller.scaling.maxTotalJobs` plus the prewarm pool. |
| rr.agentSandbox.devicePlugin.priorityClassName | string | `"system-node-critical"` | PriorityClass for the device plugin DaemonSet, so it can preempt other pods. Set to null where `system-node-critical` isn't allowed in user namespaces, e.g. on GKE without a custom ResourceQuota. |
| rr.agentSandbox.seccompProfile | string | `"retool/gvisor-seccomp.json"` | Seccomp profile for sandbox pods, relative to `/var/lib/kubelet/seccomp/`. The node installer DaemonSet copies the profile there on every node. |
| rr.agentSandbox.appArmorProfileInstaller | bool | `false` | Load an AppArmor profile for sandbox pods on every node: `true` or `"ubuntu"` for Ubuntu and Debian nodes, `"cos"` for GKE Container-Optimized OS nodes. |
| rr.agentSandbox.snapshotStorage.s3Bucket | string | `""` | S3 bucket for sandbox snapshots, so they survive pod restarts. Empty keeps no snapshots. |
| rr.agentSandbox.snapshotStorage.s3Endpoint | string | `""` | S3 endpoint URL, for S3-compatible storage. |
| rr.agentSandbox.snapshotStorage.s3Region | string | `"us-east-1"` | S3 region. |
| rr.agentSandbox.snapshotStorage.credentialsSecretName | string | `externalSecret.name`, or the chart's agent sandbox Secret | Existing Secret with the keys `awsAccessKeyId` and `awsSecretAccessKey`. |
| rr.agentSandbox.sandbox.port | int | `3017` | Port sandbox pods listen on. |
| rr.agentSandbox.sandbox.resources | object | `{"limits":{"cpu":"2","memory":"4Gi"},"requests":{"cpu":1,"memory":"2Gi"}}` | Resources for each sandbox pod. |
| rr.agentSandbox.sandbox.cpuAwareThreads | bool | `true` | Pass the sandbox CPU limit to build tools (tsc, esbuild, Rolldown, pnpm) so they size their thread pools to it. Without a CPU limit this is the node's CPU count. |
| rr.agentSandbox.sandbox.sandboxIdleTimeoutMs | int | `600000` | Milliseconds an unassigned sandbox stays idle before it exits. |
| rr.agentSandbox.sandbox.sandboxGlobalLifetimeMs | int | `9000000` | Maximum sandbox lifetime in milliseconds, regardless of activity. When reached, the sandbox is destroyed after the current agent loop ends. Defaults to 2.5 hours. |
| rr.agentSandbox.sandbox.sandboxReadyTimeoutMs | int | `20000` | Milliseconds the controller waits for a new sandbox to connect before failing the request. |
| rr.agentSandbox.sandbox.tmpDirSizeLimit | string | `"20Gi"` | Size limit of each sandbox's `/tmp` volume. |
| rr.agentSandbox.sandbox.rootfsSizeLimit | string | `"2Gi"` | Size limit of each sandbox's root filesystem volume. The root filesystem is a fixed extraction of about 600MB. |
| rr.agentSandbox.sandbox.extraEnv | list | `[]` | Extra environment variables for sandbox containers, in Kubernetes `EnvVar` form. |
| rr.agentSandbox.sandbox.annotations | object | `{}` | Annotations added to sandbox pods, the pods that run agent code. Entries override the default do-not-disrupt annotations of the same key. |
| rr.agentSandbox.controller.replicaCount | int | `1` | Number of controller replicas. With more than 1, a PodDisruptionBudget is also created. |
| rr.agentSandbox.controller.port | int | `3018` | Port the controller listens on. |
| rr.agentSandbox.controller.resources | object | `{"limits":{"cpu":"500m","memory":"512Mi"},"requests":{"cpu":"250m","memory":"256Mi"}}` | Resources for the controller pods. |
| rr.agentSandbox.controller.startupProbe.enabled | bool | `true` | Enable the controller startup probe. |
| rr.agentSandbox.controller.startupProbe.path | string | `"/livez"` | HTTP path the probe requests. |
| rr.agentSandbox.controller.startupProbe.host | string | the Pod IP | Host the probe connects to. |
| rr.agentSandbox.controller.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| rr.agentSandbox.controller.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| rr.agentSandbox.controller.startupProbe.timeoutSeconds | int | `5` | Seconds before the probe times out. |
| rr.agentSandbox.controller.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| rr.agentSandbox.controller.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| rr.agentSandbox.controller.startupProbe.failureThreshold | int | `18` | Consecutive failures before the container is restarted. |
| rr.agentSandbox.controller.scaling.prewarmPoolSize | int | `5` | Number of idle sandboxes kept ready to assign. |
| rr.agentSandbox.controller.scaling.maxTotalJobs | int | `50` | Maximum number of sandbox Jobs at once. |
| rr.agentSandbox.controller.scaling.maxConcurrentCreates | int | `3` | Maximum number of sandbox Jobs created at the same time. |
| rr.agentSandbox.controller.scaling.jobRetentionSeconds | int | `300` | Seconds a finished sandbox Job is kept before Kubernetes deletes it. |
| rr.agentSandbox.controller.scaling.assignedSandboxTtlSeconds | int | `3600` | Seconds a sandbox stays assigned to a user before it is reclaimed. |
| rr.agentSandbox.controller.scaling.reconcileIntervalMs | int | `5000` | Milliseconds between controller reconcile loops. |
| rr.agentSandbox.controller.scaling.leaderTtlMs | int | `10000` | Milliseconds a controller's leader lease lasts. |
| rr.agentSandbox.controller.scaling.leaderRenewMs | int | `3000` | Milliseconds between leader lease renewals. |
| rr.agentSandbox.controller.scaling.perUserSandboxLimit | int | `5` | Maximum number of sandboxes one user can hold at once. |
| rr.agentSandbox.proxy.replicaCount | int | `1` | Number of proxy replicas. |
| rr.agentSandbox.proxy.port | int | `3019` | Port the proxy listens on and its Service exposes. |
| rr.agentSandbox.proxy.resources | object | `{"limits":{"cpu":"1","memory":"512Mi"},"requests":{"cpu":"250m","memory":"256Mi"}}` | Resources for the proxy pods. |
| rr.agentSandbox.proxy.startupProbe.enabled | bool | `true` | Enable the proxy startup probe. |
| rr.agentSandbox.proxy.startupProbe.path | string | `"/livez"` | HTTP path the probe requests. |
| rr.agentSandbox.proxy.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| rr.agentSandbox.proxy.startupProbe.timeoutSeconds | int | `5` | Seconds before the probe times out. |
| rr.agentSandbox.proxy.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| rr.agentSandbox.proxy.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| rr.agentSandbox.proxy.startupProbe.failureThreshold | int | `18` | Consecutive failures before the container is restarted. |
| rr.agentSandbox.proxy.allowedDomains | string | `""` | Comma-separated domains sandboxes may reach through the proxy, e.g. `api.example.com,example.com`. Empty applies no domain allowlist. |
| rr.agentSandbox.proxy.backendUrl | string | the in-cluster Retool backend Service | URL the proxy uses to reach the Retool backend for token exchange. |
| rr.agentSandbox.proxy.backendDomainSuffixes | string | `""` | Comma-separated domain suffixes exempt from the proxy's private IP egress block, so sandboxes can reach your Retool backend (git clone, org libraries, thread branch data). Must match every public hostname sandboxes call, e.g. `.retool.example.com`. |
| rr.agentSandbox.proxy.sandboxProxyTimeoutMs | string | `"180000"` | Milliseconds the proxy waits on a sandbox request before timing out. Defaults to 3 minutes; empty leaves it to the proxy. |
| rr.agentSandbox.proxy.npmRegistry.url | string | `""` | npm registry the proxy fetches public packages from, e.g. an internal mirror when sandboxes have no public npm egress. Empty uses `registry.npmjs.org`. |
| rr.agentSandbox.proxy.npmRegistry.authMode | string | `"bearer"` | How the proxy authenticates to `url`. `bearer` sends a token and refuses to send a request without one; use `none` only for a registry that allows anonymous reads. |
| rr.agentSandbox.proxy.npmRegistry.authToken | string | `""` | Inline registry token for `authMode: bearer`. |
| rr.agentSandbox.proxy.npmRegistry.authTokenSecret.name | string | `""` | Existing Secret holding the registry token, instead of `authToken`. |
| rr.agentSandbox.proxy.npmRegistry.authTokenSecret.key | string | `""` | Key in `authTokenSecret.name` holding the token. Required with `authTokenSecret.name`. |
| rr.agentSandbox.proxy.npmRegistry.authTokenFile | string | `""` | Path of a mounted file holding the registry token. The proxy re-reads it every `authTokenTtlMs`, so rotating the token needs no restart. |
| rr.agentSandbox.proxy.npmRegistry.authTokenTtlMs | string | `""` | Milliseconds between re-reads of `authTokenFile`. Empty uses the proxy's default. |
| rr.agentSandbox.proxy.service.type | string | `"ClusterIP"` | Proxy Service type. Use `LoadBalancer` or `NodePort` to expose the proxy outside the cluster. |
| rr.agentSandbox.proxy.service.annotations | object | `{}` | Annotations added to the proxy Service. |
| rr.agentSandbox.proxy.ingress.enabled | bool | `false` | Create an Ingress that exposes the proxy to browsers on its own domain, for WebSocket connections. Only needed with `frontendWsProxyDomain`. |
| rr.agentSandbox.proxy.ingress.ingressClassName | string | `nil` | IngressClass for the proxy Ingress. |
| rr.agentSandbox.proxy.ingress.annotations | object | `{}` | Annotations added to the proxy Ingress, e.g. longer proxy timeouts for WebSockets. |
| rr.agentSandbox.proxy.ingress.host | string | `""` | Host the proxy Ingress serves, e.g. `sandbox.yourdomain.com`. |
| rr.agentSandbox.proxy.ingress.tls | list | `[]` | TLS configuration for the proxy Ingress, in Kubernetes `IngressTLS` form. |
| rr.agentSandbox.proxy.ingress.networkPolicy | object | `nil` | With `rr.agentSandbox.networkPolicy.enabled`, `podSelector` holds the labels of ingress controller pods allowed to reach the proxy. |
| rr.agentSandbox.controllerUrl | string | the in-cluster controller Service | URL Retool uses to reach the controller. |
| rr.agentSandbox.proxyUrl | string | `http://<fullname>-agent-sandbox-proxy.<namespace>.svc.cluster.local:<proxy.port>` | URL Retool uses to reach the proxy from inside the cluster. |
| rr.agentSandbox.frontendWsProxyDomain | string | `""` | Public URL browsers use to reach the proxy over WebSocket, e.g. `https://sandbox.yourdomain.com`. Set it only to put the proxy on its own domain, and then also enable `proxy.ingress`. Empty serves sandboxes from the Retool host. |
| rr.agentSandbox.proxyDomain | string | `""` | Not read by the chart. Use `frontendWsProxyDomain`. |
| rr.agentSandbox.wildcardSandboxes | bool | `false` | Serve each editor sandbox on its own origin, `sandbox-<id>.sandboxes.<rr.appServingLayer.domain>`, instead of under `/sandbox/<id>/` on the Retool host. On Retool versions that support it, the editor preview then loads on that origin instead of a sandboxed iframe. |
| rr.agentSandbox.frontendWildcardDomain | string | `""` | Root domain for per-sandbox origins, a lowercase hostname, instead of `sandboxes.<rr.appServingLayer.domain>`, e.g. to put sandboxes on a separate registrable domain. Turns per-sandbox origins on by itself. |
| rr.agentSandbox.networkPolicy.enabled | bool | `false` | Create NetworkPolicies for the sandbox, controller and proxy pods. Strongly recommended in production to isolate sandbox egress. |
| rr.agentSandbox.networkPolicy.blockedRanges | list | `["169.254.0.0/16","10.0.0.0/8","172.16.0.0/12","192.168.0.0/16","100.64.0.0/10","127.0.0.0/8","0.0.0.0/8"]` | IPv4 CIDRs the proxy may not send sandbox traffic to. Keep in sync with the proxy's own built-in block list. |
| rr.agentSandbox.networkPolicy.blockedRanges6 | list | `["fc00::/7","fe80::/10","::1/128"]` | IPv6 CIDRs the proxy may not send sandbox traffic to. Empty drops the proxy's IPv6 egress rule. |
| rr.agentSandbox.networkPolicy.dnsSelector | object | `{"namespaceSelector":{"matchLabels":{"kubernetes.io/metadata.name":"kube-system"}},"podSelector":{"matchLabels":{"k8s-app":"kube-dns"}}}` | Peer (`namespaceSelector` and `podSelector`) DNS traffic is allowed to, typically kube-dns. Set it and `dnsCidrs` both empty to allow DNS to any destination (not recommended). |
| rr.agentSandbox.networkPolicy.dnsCidrs | list | `[]` | Extra DNS resolver CIDRs allowed on port 53, alongside `dnsSelector`. |
| rr.agentSandbox.networkPolicy.extraEgress | list | `[]` | Extra egress rules for sandbox pods, in Kubernetes `NetworkPolicyEgressRule` form. |
| rr.agentSandbox.networkPolicy.controllerExtraEgress | list | `[]` | Extra egress rules for the controller, in Kubernetes `NetworkPolicyEgressRule` form. |
| rr.agentSandbox.networkPolicy.proxyExtraEgress | list | `[]` | Extra egress rules for the proxy, in Kubernetes `NetworkPolicyEgressRule` form. |
| rr.agentSandbox.networkPolicy.extraIngressFrom | list | `[]` | Extra peers (`podSelector`, `namespaceSelector` or `ipBlock`) allowed to reach the controller and proxy. The backend, workflow backend, jobs runner and worker pods are always allowed. |
| rr.agentSandbox.networkPolicy.backendAllowlist | list | `[]` | CIDRs the proxy may reach even inside `blockedRanges`, e.g. a private backend endpoint. The in-cluster backend pods are allowed automatically unless `proxy.backendUrl` is set. |
| rr.agentSandbox.networkPolicy.postgresPort | int | `5432` | Postgres port the controller and proxy may reach when `postgres.url` or `postgres.urlSecretName` is used, since the chart can't read it from the DSN. Null removes the Postgres egress rules. |
| rr.agentSandbox.networkPolicy.postgresAllowlist | list | `[]` | Postgres destinations allowed on the Postgres port: CIDR strings or `podSelector`/`namespaceSelector` peers. Required for an external Postgres; the in-cluster subchart is allowed automatically. |
| rr.agentSandbox.networkPolicy.postgresAllowAny | bool | `false` | Allow Postgres traffic to any destination, e.g. for a DSN from `postgres.urlSecretName`. Reopens `blockedRanges` on that port. |
| rr.agentSandbox.networkPolicy.ingressFrom | list | `[]` | Peers allowed to reach sandbox pods, replacing the default of the Retool backend pods. The controller and proxy use `extraIngressFrom` instead. |
| rr.agentSandbox.nodeSelector | object | `{}` | Node selector for the agent sandbox pods and DaemonSets. Empty uses the top-level `nodeSelector`. |
| rr.agentSandbox.tolerations | list | `[]` | Tolerations for the agent sandbox pods and DaemonSets. Empty uses the top-level `tolerations`. |
| rr.agentSandbox.affinity | object | `{}` | Affinity for the agent sandbox controller and proxy pods. |
| rr.gitServer.enabled | bool | `rr.enabled` | Run the React Retool git server. Leave empty to follow `rr.enabled`. Needs exactly one provider in `rr.blobStorage`. |
| rr.gitServer.repackThreshold | int | Retool's built-in default (100) | Number of loose objects that makes the git server repack them. Sets `RR_GIT_REPACK_THRESHOLD`. |
| rr.gitServer.skipBlobStorageValidation | bool | `false` | Only warn in the install notes, instead of failing, when the git server is enabled and the chart finds no blob storage. Set it when `RR_BLOB_STORAGE_PROVIDER` and `RR_DEFAULT_*` come from `envFrom`. |
| rr.gitServer.separate.enabled | bool | `false` | Run the git server as its own Deployment and Service instead of inside the backend pods. |
| rr.gitServer.separate.replicaCount | int | `1` | Number of git server replicas. |
| rr.gitServer.separate.port | int | `3010` | Port the git server listens on (`RR_GIT_SERVER_PORT`) and its Service exposes. |
| rr.gitServer.separate.resources | object | `{}` | Resources for the git server pods. Empty uses the top-level `resources`. |
| rr.gitServer.separate.affinity | object | `{}` | Affinity for the git server pods. Empty uses the top-level `affinity`. |
| rr.gitServer.separate.annotations | object | `{}` | Annotations added to the git server pods. |
| rr.gitServer.separate.labels | object | `{}` | Labels added to the git server pods. |
| rr.gitServer.separate.startupProbe.enabled | bool | `true` | Enable the git server startup probe. |
| rr.gitServer.separate.startupProbe.tcpSocket | bool | `true` | Probe the git server port with a TCP connection instead of an HTTP request. |
| rr.gitServer.separate.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| rr.gitServer.separate.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| rr.gitServer.separate.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| rr.gitServer.separate.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| rr.gitServer.separate.startupProbe.failureThreshold | int | `18` | Consecutive failures before the container is restarted. With the defaults, the git server has 3 minutes to start. |
| rr.gitServer.separate.service.annotations | object | `{}` | Annotations added to the git server Service. |
| rr.gitServer.separate.service.labels | object | `{}` | Labels added to the git server Service. |
| rr.appServingLayer.enabled | bool | `false` | Serve published React Retool apps on their own origins under `domain`. Requires the git server (`rr.gitServer`), wildcard DNS and a wildcard certificate for `*.<domain>`, and Retool 4.78.0 or later. Doesn't follow `rr.enabled`. |
| rr.appServingLayer.domain | string | `nil` | Domain published apps are served under, a lowercase hostname, e.g. `apps.retool.example.com`. Each app gets its own subdomain. Required when `enabled`. |
| rr.appServingLayer.port | int | `3010` | Port the serving layer listens on and its Service exposes. |
| rr.appServingLayer.ingress.enabled | bool | `false` | Create an Ingress that routes `*.<domain>` to the serving layer and, when per-sandbox origins are on, `*.<sandbox domain>` to the agent sandbox proxy. |
| rr.appServingLayer.ingress.ingressClassName | string | `""` | IngressClass for the serving layer Ingress. |
| rr.appServingLayer.ingress.annotations | object | `{}` | Annotations added to the serving layer Ingress. |
| rr.appServingLayer.ingress.tls | list | `[]` | TLS configuration for the serving layer Ingress, in Kubernetes `IngressTLS` form. |
| rr.appServingLayer.service.annotations | object | `{}` | Annotations added to the serving layer Service. |
| rr.appServingLayer.service.labels | object | `{}` | Labels added to the serving layer Service. |
| rr.appServingLayer.separate.enabled | bool | `false` | Run the serving layer as its own `<fullname>-app-serving-layer` Deployment and PodDisruptionBudget instead of on the main backend pods. |
| rr.appServingLayer.separate.replicaCount | int | `1` | Number of serving layer replicas. |
| rr.appServingLayer.separate.terminationGracePeriodSeconds | int | `616` | Seconds the serving layer pods get to shut down. The serving layer drains in-flight requests for up to 480 seconds. |
| rr.appServingLayer.separate.resources | object | `{}` | Resources for the serving layer pods. Empty uses the top-level `resources`. |
| rr.appServingLayer.separate.affinity | object | `{}` | Affinity for the serving layer pods. Empty uses the top-level `affinity`. |
| rr.appServingLayer.separate.annotations | object | `{}` | Annotations added to the serving layer pods. |
| rr.appServingLayer.separate.labels | object | `{}` | Labels added to the serving layer pods. |
| rr.appServingLayer.separate.startupProbe.enabled | bool | `true` | Enable the serving layer startup probe. |
| rr.appServingLayer.separate.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| rr.appServingLayer.separate.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| rr.appServingLayer.separate.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| rr.appServingLayer.separate.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| rr.appServingLayer.separate.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| rr.appServingLayer.separate.startupProbe.failureThreshold | int | `18` | Consecutive failures before the container is restarted. |
| rr.blobStorage.s3 | object | `nil` | S3 or S3-compatible bucket: `bucket`, `region`, `endpoint`, and `accessKeyId` with `secretAccessKey` or `secretAccessKeySecretName`/`secretAccessKeySecretKey` (default key `secret-access-key`). Omit the credentials to use the AWS default credential chain. |
| rr.blobStorage.gcs | object | `nil` | Google Cloud Storage bucket: `bucket`, and `credentials` or `credentialsSecretName`/`credentialsSecretKey` (default key `credentials.json`). Omit the credentials to use Application Default Credentials. |
| rr.blobStorage.azure | object | `nil` | Azure Blob Storage container: `container`, and `connectionString` or `connectionStringSecretName`/`connectionStringSecretKey` (default key `connection-string`). Set `accountUrl` instead to authenticate with a managed identity. |
| agents.enabled | bool | `false` | Deploy the agent and agent eval workers. Also turns on Workflows, which agents need. |
| agents.labels | object | `{}` | Labels added to agent and agent eval worker pods. `worker.labels` and `evalWorker.labels` add to or override these. |
| agents.annotations | object | `{}` | Annotations added to agent and agent eval worker pods. `worker.annotations` and `evalWorker.annotations` add to or override these. |
| agents.dbConnectorTimeout | int | `config.dbConnectorTimeout`, else `5400000` | Query timeout for agent and agent eval workers, in milliseconds. |
| agents.affinity | object | top-level `affinity` | Affinity for agent and agent eval worker pods. `worker.affinity` and `evalWorker.affinity` take precedence. |
| agents.config.nodeOptions | string | `--max_old_space_size=1024` | Node.js options for the worker processes, e.g. `--max_old_space_size=2048`. |
| agents.config.otelCollector.enabled | bool | `false` | Send Temporal worker metrics to an OpenTelemetry Collector. |
| agents.config.otelCollector.endpoint | string | port 4317 on the node's IP | Collector OTLP endpoint, e.g. `http://otel-collector.monitoring:4317`. |
| agents.config.environmentVariables | list | `nil` | Extra environment variables for the worker containers only, in Kubernetes `EnvVar` form. |
| agents.worker.replicaCount | int | `1` | Number of agent worker replicas. |
| agents.worker.postgresPoolMaxSize | int | `100` | Maximum database connection pool size for agent workers. |
| agents.worker.labels | object | `{}` | Labels added to agent worker pods, on top of `agents.labels`. |
| agents.worker.annotations | object | `{}` | Annotations added to agent worker pods, on top of `agents.annotations`. |
| agents.worker.affinity | object | `agents.affinity` | Affinity for agent worker pods. |
| agents.worker.startupProbe.enabled | bool | `true` | Enable the agent worker startup probe. |
| agents.worker.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| agents.worker.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| agents.worker.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| agents.worker.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| agents.worker.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| agents.worker.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| agents.worker.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| agents.worker.startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. |
| agents.worker.resources | object | `{"limits":{"cpu":"2000m","memory":"4096Mi"},"requests":{"cpu":"1000m","memory":"2048Mi"}}` | Resources for agent worker pods. |
| agents.evalWorker.replicaCount | int | `1` | Number of agent eval worker replicas. |
| agents.evalWorker.postgresPoolMaxSize | int | `100` | Maximum database connection pool size for agent eval workers. |
| agents.evalWorker.labels | object | `{}` | Labels added to agent eval worker pods, on top of `agents.labels`. |
| agents.evalWorker.annotations | object | `{}` | Annotations added to agent eval worker pods, on top of `agents.annotations`. |
| agents.evalWorker.affinity | object | `agents.affinity` | Affinity for agent eval worker pods. |
| agents.evalWorker.startupProbe.enabled | bool | `true` | Enable the agent eval worker startup probe. |
| agents.evalWorker.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| agents.evalWorker.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| agents.evalWorker.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| agents.evalWorker.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| agents.evalWorker.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| agents.evalWorker.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| agents.evalWorker.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| agents.evalWorker.startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. |
| agents.evalWorker.resources | object | `{"limits":{"cpu":"2000m","memory":"4096Mi"},"requests":{"cpu":"1000m","memory":"2048Mi"}}` | Resources for agent eval worker pods. |
| retoolos.enabled | bool | `false` | Deploy the RetoolOS worker and enable RetoolOS search and Slack messaging. |
| retoolos.labels | object | `{}` | Labels added to RetoolOS worker pods. `worker.labels` adds to or overrides these. |
| retoolos.annotations | object | `{}` | Annotations added to RetoolOS worker pods. `worker.annotations` adds to or overrides these. |
| retoolos.dbConnectorTimeout | int | `config.dbConnectorTimeout`, else `5400000` | Query timeout for the RetoolOS worker, in milliseconds. |
| retoolos.slack.mode | string | `"socket"` | How Slack delivers events: `socket` (Socket Mode, outbound only) or `http` (public request URL). |
| retoolos.slack.secretName | string | `nil` | Name of an existing Secret in the release namespace holding the Slack app credentials. Don't combine with `RETOOLOS_SLACK_*` settings in `env`. |
| retoolos.config.nodeOptions | string | `--max_old_space_size=1024` | Node.js options for the worker process, e.g. `--max_old_space_size=2048`. |
| retoolos.config.otelCollector.enabled | bool | `false` | Send Temporal worker metrics to an OpenTelemetry Collector. |
| retoolos.config.otelCollector.endpoint | string | port 4317 on the node's IP | Collector OTLP endpoint, e.g. `http://otel-collector.monitoring:4317`. |
| retoolos.config.environmentVariables | list | `nil` | Extra environment variables for the worker container only, in Kubernetes `EnvVar` form. |
| retoolos.worker.replicaCount | int | `1` | Number of RetoolOS worker replicas. |
| retoolos.worker.postgresPoolMaxSize | int | `100` | Maximum database connection pool size for the RetoolOS worker. |
| retoolos.worker.labels | object | `{}` | Labels added to RetoolOS worker pods, on top of `retoolos.labels`. |
| retoolos.worker.annotations | object | `{}` | Annotations added to RetoolOS worker pods, on top of `retoolos.annotations`. |
| retoolos.worker.affinity | object | top-level `affinity` | Affinity for RetoolOS worker pods. |
| retoolos.worker.startupProbe.enabled | bool | `true` | Enable the RetoolOS worker startup probe. |
| retoolos.worker.startupProbe.path | string | `"/api/checkHealth"` | HTTP path the probe requests. |
| retoolos.worker.startupProbe.host | string | the Pod IP | Host the probe connects to. See `livenessProbe.host`. |
| retoolos.worker.startupProbe.scheme | string | `HTTP` | Scheme the probe uses. |
| retoolos.worker.startupProbe.initialDelaySeconds | int | `0` | Seconds after container start before the first probe. |
| retoolos.worker.startupProbe.timeoutSeconds | int | `10` | Seconds before the probe times out. |
| retoolos.worker.startupProbe.periodSeconds | int | `10` | Seconds between probes. |
| retoolos.worker.startupProbe.successThreshold | int | `1` | Consecutive successes before the probe passes. |
| retoolos.worker.startupProbe.failureThreshold | int | `30` | Consecutive failures before the container is restarted. |
| retoolos.worker.resources | object | `{"limits":{"cpu":"2000m","memory":"4096Mi"},"requests":{"cpu":"1000m","memory":"2048Mi"}}` | Resources for RetoolOS worker pods. |
| temporal.enabled | bool | `false` | Connect to an existing Temporal cluster instead of deploying one with `retool-temporal-services-helm`. |
| temporal.host | string | `nil` | Discoverable service name of the Temporal frontend service. |
| temporal.port | int | `nil` | Port of the Temporal frontend service. |
| temporal.namespace | string | `nil` | Temporal namespace for Retool's workflows. |
| temporal.sslEnabled | bool | `false` | Use TLS when connecting to Temporal. |
| temporal.sslCert | string | `nil` | Base64-encoded TLS client certificate for mTLS. |
| temporal.sslKey | string | `nil` | Base64-encoded TLS client certificate key for mTLS. Prefer `temporal.sslKeySecretName`. |
| temporal.sslKeySecretName | string | `nil` | Name of an existing Secret holding the base64-encoded TLS client certificate key. Use instead of `temporal.sslKey`. |
| temporal.sslKeySecretKey | string | `temporal-tls-key` | Key in `temporal.sslKeySecretName` holding the TLS client certificate key. |
| retool-temporal-services-helm.enabled | bool | `false` | Deploy a new Temporal cluster alongside Retool for workflows. Incompatible with `temporal.enabled`. |
| persistentVolumeClaim.enabled | bool | `false` | Mount a PersistentVolumeClaim into the backend, jobs-runner, dbconnector, multiplayer, MCP, git server and app serving layer pods. Creates the PVC unless `existingClaim` is set. |
| persistentVolumeClaim.existingClaim | string | `""` | Name of an existing PVC to use instead of creating one. Older values files set `false`, which counts as unset. |
| persistentVolumeClaim.annotations | object | `{}` | Annotations added to the created PVC. |
| persistentVolumeClaim.accessModes | list | `["ReadWriteOnce"]` | Access modes of the created PVC. |
| persistentVolumeClaim.size | string | `"15Gi"` | Requested size of the created PVC. |
| persistentVolumeClaim.storageClass | string | `""` | StorageClass of the created PVC. `"-"` sets `storageClassName: ""`, which disables dynamic provisioning; empty uses the cluster default. |
| persistentVolumeClaim.mountPath | string | `"/retool_backend/pv-data"` | Path the volume is mounted at. Empty adds the volume to the pods without mounting it. |
| securityContext.enabled | bool | `false` | Set a pod security context with `runAsUser` and `fsGroup` on the main Retool pods. The code executor, JS executor, agent sandbox and telemetry pods set their own. |
| securityContext.runAsUser | int | `1000` | User ID the containers run as. |
| securityContext.fsGroup | int | `2000` | Group ID that owns mounted volumes. |
| securityContext.extraSecurityContext | object | `{}` | Additional pod security context fields for the main Retool pods except the dbconnector, in Kubernetes `PodSecurityContext` form. Applied when `enabled` is true. |
| extraConfigMapMounts | list | `[]` | ConfigMaps to mount into the Retool containers. Currently broken: a non-empty list renders an invalid backend Deployment. Mount ConfigMaps with `extraVolumes` and `extraVolumeMounts` instead. |
| initContainers | object | `{}` | Init containers for the Retool pods, as a map of container name to container spec. |
| extraManifests | list | `[]` | Extra Kubernetes manifests to deploy with the chart. Each is rendered with `tpl`, so it can use template expressions. |
| securityGroupPolicy.enabled | bool | `false` | Create an AWS SecurityGroupPolicy for Retool pods (EKS security groups for pods). |
| securityGroupPolicy.groupIds | list | `[]` | Security group IDs to attach, e.g. `[sg-0123456789abcdef0]`. |
| hostAliases | list | `[]` | Host aliases for the backend pods, in Kubernetes `HostAlias` form. |
| clusterDomain | string | `"cluster.local"` | The cluster's DNS domain. Retool gets fully qualified Service addresses (`<service>.<namespace>.svc.<clusterDomain>`), since it resolves them without the pod's DNS search list. |
| telemetry.enabled | bool | `true` | Deploy a telemetry pod that collects metrics and logs from the other pods in this release. It forwards them to Retool when `telemetry.sendToRetool.enabled` is true, and to your own destinations via `telemetry.customVectorConfig`. |
| telemetry.nameOverride | string | `telemetry` | Replaces `telemetry` in the names of the telemetry Service, ServiceAccount and ClusterRole and in its `app.kubernetes.io/name` label. That label is part of the Deployment's immutable selector, so changing it on an installed release needs the Deployment recreated. |
| telemetry.sendToRetool.enabled | bool | `true` | Forward telemetry to Retool for proactive monitoring and bug identification. Only applies when `telemetry.enabled` is true. |
| telemetry.sendToRetool.inputs | list | `["metrics"]` | Inputs to forward to Retool. Must not be empty when `telemetry.sendToRetool.enabled` is true. |
| telemetry.image.repository | string | `"tryretool/telemetry"` | Telemetry image repository. |
| telemetry.image.tag | string | `image.tag` | Telemetry image tag. |
| telemetry.image.pullPolicy | string | `"IfNotPresent"` | Image pull policy for the telemetry container. |
| telemetry.resources | object | `{"limits":{"cpu":"500m","memory":"1Gi"},"requests":{"cpu":"128m","memory":"256Mi"}}` | Resources for the telemetry container. |
| telemetry.customVectorConfig | object | `{}` | Extra [Vector](https://vector.dev/docs/reference/configuration/) configuration for the telemetry pod, e.g. additional sinks for the collected data. Rendered with `tpl`. |
| telemetry.customGrafanaAgentConfig | string | `nil` | Extra [Grafana Agent](https://grafana.com/docs/agent/latest/flow/) configuration for the telemetry pod, e.g. additional sources. Grafana Agent runs in Flow mode, so this must use River syntax. |
| telemetry.serviceAccount.create | bool | `true` | Create a ServiceAccount for the telemetry pod. |
| telemetry.serviceAccount.name | string | `<release>-telemetry` when `telemetry.serviceAccount.create` is true, otherwise `default` | ServiceAccount for the telemetry pod. |
| telemetry.serviceAccount.annotations | object | `nil` | Annotations for the created ServiceAccount. |
| telemetry.serviceAccount.automountToken | bool | `true` | Mount the ServiceAccount token into the telemetry pod. It needs the token to read pods and logs from the Kubernetes API. |
| telemetry.rbac.create | bool | `true` | Create a ClusterRole and ClusterRoleBinding that let the telemetry pod read namespaces, nodes, pods and pod logs. |
| telemetry.extraEnv | list | `[]` | Extra environment variables for the telemetry container. |
| telemetry.extraAnnotations | object | `{}` | Extra annotations for the telemetry pod. |
| telemetry.extraPodSpec | object | `{}` | Extra fields added to the telemetry pod spec. Its `nodeSelector` and `tolerations` replace the top-level `nodeSelector` and `tolerations`. |
| telemetry.extraVolumes | list | `[]` | Extra volumes for the telemetry pod. |
| telemetry.extraVolumeMounts | list | `[]` | Extra volume mounts for the telemetry container. |
| telemetry.extraPorts | list | `[]` | Extra container ports for the telemetry container. |
| telemetry.extraContainerSpec | object | `{}` | Extra fields added to the telemetry container spec. |

----------------------------------------------
Autogenerated from chart metadata using [helm-docs v1.14.2](https://github.com/norwoodj/helm-docs/releases/v1.14.2)
