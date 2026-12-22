{{/*
Expand the name of the chart.
*/}}
{{- define "retool.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "retool.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Append a suffix to retool.fullname while preserving the 63-character DNS label
limit used by Service names and label values.
*/}}
{{- define "retool.fullnameWithSuffix" -}}
{{- $root := index . 0 -}}
{{- $suffix := index . 1 -}}
{{- printf "%s-%s" (include "retool.fullname" $root | trunc (sub 62 (len $suffix) | int) | trimSuffix "-") $suffix | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{/*
Resolve the public OAuth host. mcp.config.oauthMainDomain takes precedence over
env.BASE_DOMAIN. Secret-backed values cannot be resolved at template time.
*/}}
{{- define "retool.mcp.oauthMainDomain" -}}
{{- $mcpConfig := (.Values.mcp.config | default dict) -}}
{{- $domain := ($mcpConfig.oauthMainDomain | default "") -}}
{{- if not $domain -}}
{{- $baseDomain := get (.Values.env | default dict) "BASE_DOMAIN" | default "" -}}
{{- if kindIs "map" $baseDomain -}}
{{- $domain = get $baseDomain "value" | default "" -}}
{{- else -}}
{{- $domain = $baseDomain -}}
{{- end -}}
{{- end -}}
{{- trimSuffix "/" (trimPrefix "http://" (trimPrefix "https://" (toString $domain))) -}}
{{- end }}

{{/* Resolve MCP routing mode and reject incompatible explicit route flags. */}}
{{- define "retool.mcp.routingMode" -}}
{{- $mcp := .Values.mcp | default dict -}}
{{- $routing := $mcp.routing | default dict -}}
{{- $mode := $routing.mode -}}
{{- if not (hasKey $routing "mode") -}}
{{- if $mcp.enabled -}}
{{- fail "mcp.routing.mode is missing: when upgrading from an older chart, use --reset-then-reuse-values so Helm loads the new chart defaults, or explicitly set mcp.routing.mode=direct (compatible default) or backendRelay (Retool 4.0.7+)" -}}
{{- else -}}
{{- $mode = "direct" -}}
{{- end -}}
{{- end -}}
{{- if not (has $mode (list "backendRelay" "direct")) -}}
{{- fail (printf "mcp.routing.mode must be \"backendRelay\" or \"direct\" (got %q)" (toString $mode)) -}}
{{- end -}}
{{- range $surface := list "ingress" "httpRoute" -}}
  {{- $legacy := get $mcp $surface | default dict -}}
  {{- $enabled := get $legacy "enabled" -}}
  {{- if and (hasKey $legacy "enabled") (not (kindIs "bool" $enabled)) (not (kindIs "invalid" $enabled)) -}}
    {{- fail (printf "mcp.%s.enabled must be true, false, or null" $surface) -}}
  {{- end -}}
  {{- if and $mcp.enabled (eq $mode "backendRelay") $enabled -}}
    {{- fail (printf "mcp.%s.enabled=true conflicts with mcp.routing.mode=backendRelay: remove mcp.%s.enabled or set it to false to route through the main Retool Service; use mcp.routing.mode=direct to keep dedicated routes" $surface $surface) -}}
  {{- end -}}
{{- end -}}
{{- $mode -}}
{{- end }}

{{/*
MCP Service env var for the main Retool backend. Explicit backend env settings
take precedence over the chart-generated in-cluster Service URL.
*/}}
{{- define "retool.mcp.backendEnvVars" -}}
{{- if .Values.mcp.enabled }}
{{- $backendHasMcpServiceIngressDomain := hasKey (.Values.env | default dict) "MCP_SERVICE_INGRESS_DOMAIN" -}}
{{- range .Values.environmentVariables }}
{{- if eq .name "MCP_SERVICE_INGRESS_DOMAIN" }}
{{- $backendHasMcpServiceIngressDomain = true }}
{{- end }}
{{- end }}
{{- if not $backendHasMcpServiceIngressDomain }}
{{- $mcpService := .Values.mcp.service | default dict }}
- name: MCP_SERVICE_INGRESS_DOMAIN
  value: {{ printf "http://%s.%s:%v" (include "retool.mcp.name" .) (include "retool.serviceDomain" .) ($mcpService.externalPort | default 4010) | quote }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Render an MCP-related Ingress path. By default paths route to the MCP service.
target: backendInternal routes to the backend API Service.
*/}}
{{- define "retool.ingress.mcpPath" -}}
{{- $root := .root -}}
{{- $path := .path -}}
{{- $target := .target | default ($path.target | default "mcp") -}}
{{- if not (or (eq $target "mcp") (eq $target "backendInternal")) -}}
{{- fail (printf "Invalid mcp.ingress.paths target %q for path %q. Valid targets are \"mcp\" and \"backendInternal\"." $target $path.path) -}}
{{- end -}}
{{- $mcpService := (($root.Values.mcp).service) | default dict -}}
{{- $serviceName := include "retool.mcp.name" $root -}}
{{- $servicePort := $path.port | default ($mcpService.externalPort | default 4010) -}}
{{- $pathType := $path.pathType | default "ImplementationSpecific" -}}
{{- if eq $target "backendInternal" -}}
{{- $serviceName = include "retool.backendInternal.name" $root -}}
{{- $servicePort = $path.port | default (.backendInternalPort | default 3001) -}}
{{- end -}}
- path: {{ $path.path }}
  {{- if (semverCompare ">=1.18-0" $root.Capabilities.KubeVersion.Version) }}
  pathType: {{ $pathType }}
  {{- end }}
  backend:
    {{- if semverCompare ">=1.19-0" $root.Capabilities.KubeVersion.Version }}
    service:
      name: {{ $serviceName }}
      port:
        number: {{ $servicePort }}
    {{- else }}
    serviceName: {{ $serviceName }}
    servicePort: {{ $servicePort }}
    {{- end }}
{{- end }}

{{/*
Render an MCP-related HTTPRoute rule. By default rules route to the MCP service.
target: backendInternal routes to the backend API Service.
*/}}
{{- define "retool.httpRoute.mcpRule" -}}
{{- $root := .root -}}
{{- $rule := .rule -}}
{{- $target := .target | default ($rule.target | default "mcp") -}}
{{- if not (or (eq $target "mcp") (eq $target "backendInternal")) -}}
{{- fail (printf "Invalid mcp.httpRoute.rules target %q for path %q. Valid targets are \"mcp\" and \"backendInternal\"." $target $rule.path) -}}
{{- end -}}
{{- $mcpService := (($root.Values.mcp).service) | default dict -}}
{{- $serviceName := include "retool.mcp.name" $root -}}
{{- $servicePort := $rule.port | default ($mcpService.externalPort | default 4010) -}}
{{- $pathType := $rule.pathType | default "PathPrefix" -}}
{{- if eq $target "backendInternal" -}}
{{- $serviceName = include "retool.backendInternal.name" $root -}}
{{- $servicePort = $rule.port | default (.backendInternalPort | default 3001) -}}
{{- $pathType = $rule.pathType | default "Exact" -}}
{{- end -}}
- matches:
    - path:
        type: {{ $pathType }}
        value: {{ $rule.path }}
  backendRefs:
    - name: {{ $serviceName }}
      port: {{ $servicePort }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "retool.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}


{{/*
DEPLOYMENT_TEMPLATE_{TYPE,VERSION} reporting. Both default to the plain chart
identity. The top-level `deploymentTemplateType` / `deploymentTemplateVersion`
values are reserved overrides for first-party wrappers (Retool's self-hosted
blueprints) and are deliberately not documented in values.yaml.
*/}}
{{- define "retool.deploymentTemplateType" -}}
{{- .Values.deploymentTemplateType | default "k8s-helm" | quote -}}
{{- end -}}

{{- define "retool.deploymentTemplateVersion" -}}
{{- .Values.deploymentTemplateVersion | default .Chart.Version | quote -}}
{{- end -}}

{{/*
Common labels
*/}}
{{- define "retool.labels" -}}
helm.sh/chart: {{ include "retool.chart" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels for main backend. Note changes here will require deployment
recreation and incur downtime. The "app.kubernetes.io/instance" label should
also be included in all deployments, so telemetry knows how to find logs.
*/}}
{{- define "retool.selectorLabels" -}}
app.kubernetes.io/name: {{ include "retool.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Selector labels for standalone dbconnector. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.dbconnector.selectorLabels" -}}
retoolService: {{ include "retool.dbconnector.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for standalone dbconnector.
*/}}
{{- define "retool.dbconnector.labels" -}}
app.kubernetes.io/name: {{ include "retool.dbconnector.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: dbconnector
{{- end }}

{{/*
Selector labels for workflow backend. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.workflowBackend.selectorLabels" -}}
retoolService: {{ include "retool.workflowBackend.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for workflow backend.
*/}}
{{- define "retool.workflowBackend.labels" -}}
app.kubernetes.io/name: {{ include "retool.workflowBackend.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: workflow-backend
{{- end }}

{{/*
Selector labels for workflow worker. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.workflowWorker.selectorLabels" -}}
retoolService: {{ include "retool.workflowWorker.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for workflow worker.
*/}}
{{- define "retool.workflowWorker.labels" -}}
app.kubernetes.io/name: {{ include "retool.workflowWorker.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: workflow-worker
{{- end }}

{{/*
Selector labels for code executor. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.codeExecutor.selectorLabels" -}}
retoolService: {{ include "retool.codeExecutor.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for code executor.
*/}}
{{- define "retool.codeExecutor.labels" -}}
app.kubernetes.io/name: {{ include "retool.codeExecutor.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: code-executor
{{- end }}

{{/*
Selector labels for js executor. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.jsExecutor.selectorLabels" -}}
retoolService: {{ include "retool.jsExecutor.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for js executor.
*/}}
{{- define "retool.jsExecutor.labels" -}}
app.kubernetes.io/name: {{ include "retool.jsExecutor.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: js-executor
{{- end }}

{{/*
Selector labels for agent worker. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.agentWorker.selectorLabels" -}}
retoolService: {{ include "retool.agentWorker.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for agent worker.
*/}}
{{- define "retool.agentWorker.labels" -}}
app.kubernetes.io/name: {{ include "retool.agentWorker.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: agent-worker
{{- end }}

{{/*
Selector labels for agent eval worker. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.agentEvalWorker.selectorLabels" -}}
retoolService: {{ include "retool.agentEvalWorker.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for agent eval worker.
*/}}
{{- define "retool.agentEvalWorker.labels" -}}
app.kubernetes.io/name: {{ include "retool.agentEvalWorker.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: agent-eval-worker
{{- end }}

{{/*
Selector labels for RetoolOS worker. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.retoolosWorker.selectorLabels" -}}
retoolService: {{ include "retool.retoolosWorker.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for RetoolOS worker.
*/}}
{{- define "retool.retoolosWorker.labels" -}}
app.kubernetes.io/name: {{ include "retool.retoolosWorker.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: retoolos-temporal-worker
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "retool.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "retool.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Render map-style env values as Kubernetes EnvVar entries.
Scalar values are always quoted so YAML booleans and numbers become strings.
Map values allow structured EnvVar fields such as valueFrom.
*/}}
{{- define "retool.env" -}}
{{- range $key, $value := . }}
- name: {{ $key | quote }}
{{- if kindIs "map" $value }}
{{- if hasKey $value "value" }}
  value: {{ get $value "value" | quote }}
{{- end }}
{{- range $field, $fieldValue := omit $value "value" }}
  {{ $field }}:
{{ toYaml $fieldValue | indent 4 }}
{{- end }}
{{- else }}
  value: {{ $value | quote }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Return "1" when a top-level env setting already owns a variable.

Chart-derived defaults use this helper to avoid emitting a duplicate EnvVar.
For example, `env.RETOOLOS_SEARCH_ENABLED: false` must override the chart's
RetoolOS default. Values supplied through envFrom cannot be inspected while the
chart renders; use env, environmentVariables, or environmentSecrets to override
a chart-derived default.

Usage: include "retool.envVarIsExplicit" (dict "root" . "name" "MY_VAR")
*/}}
{{- define "retool.envVarIsExplicit" -}}
{{- $name := .name -}}
{{- $found := hasKey (.root.Values.env | default dict) $name -}}
{{- range .root.Values.environmentVariables -}}
{{- if eq .name $name -}}{{- $found = true -}}{{- end -}}
{{- end -}}
{{- range .root.Values.environmentSecrets -}}
{{- if eq .name $name -}}{{- $found = true -}}{{- end -}}
{{- end -}}
{{- if $found -}}1{{- end -}}
{{- end -}}

{{/*
Render a container startupProbe from a values block.
Pass dict "probe" and "port" (name or number). Set probe.tcpSocket to use a
TCP probe instead of httpGet (git-server). Empty when probe.enabled is false.
*/}}
{{- define "retool.startupProbe" -}}
{{- $p := .probe | default dict -}}
{{- if $p.enabled }}
startupProbe:
  {{- if $p.tcpSocket }}
  tcpSocket:
    port: {{ .port }}
  {{- else }}
  httpGet:
    path: {{ $p.path }}
    port: {{ .port }}
    {{- with $p.host }}
    host: {{ . | quote }}
    {{- end }}
    {{- with $p.scheme }}
    scheme: {{ . }}
    {{- end }}
  {{- end }}
  initialDelaySeconds: {{ $p.initialDelaySeconds }}
  timeoutSeconds: {{ $p.timeoutSeconds }}
  periodSeconds: {{ $p.periodSeconds }}
  successThreshold: {{ $p.successThreshold }}
  {{- with $p.failureThreshold }}
  failureThreshold: {{ . }}
  {{- end }}
{{- end }}
{{- end }}

{{- define "retool.postgresql.fullname" -}}
{{- $name := default "postgresql" .Values.postgresql.nameOverride -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Set postgresql ssl_enabled
*/}}
{{- define "retool.postgresql.ssl_enabled" -}}
{{- if .Values.postgresql.enabled -}}
{{- .Values.postgresql.ssl_enabled | quote -}}
{{- else -}}
{{- .Values.config.postgresql.ssl_enabled | quote -}}
{{- end -}}
{{- end -}}

{{/*
Set postgresql host
*/}}
{{- define "retool.postgresql.host" -}}
{{- if .Values.postgresql.enabled -}}
{{- include "retool.postgresql.fullname" . | quote -}}
{{- else -}}
{{- .Values.config.postgresql.host | quote -}}
{{- end -}}
{{- end -}}

{{/*
Set postgresql port
*/}}
{{- define "retool.postgresql.port" -}}
{{- if .Values.postgresql.enabled -}}
{{- .Values.postgresql.service.port | quote -}}
{{- else -}}
{{- .Values.config.postgresql.port | quote -}}
{{- end -}}
{{- end -}}

{{/*
Set postgresql db
*/}}
{{- define "retool.postgresql.database" -}}
{{- if .Values.postgresql.enabled -}}
{{- .Values.postgresql.auth.database | quote -}}
{{- else if .Values.config.postgresql.db -}}
{{- .Values.config.postgresql.db | quote -}}
{{- else -}}
{{- .Values.config.postgresql.database | quote -}}
{{- end -}}
{{- end -}}

{{/*
Set postgresql user
*/}}
{{- define "retool.postgresql.user" -}}
{{- if .Values.postgresql.enabled -}}
{{- .Values.postgresql.auth.username | quote -}}
{{- else -}}
{{- .Values.config.postgresql.user | quote -}}
{{- end -}}
{{- end -}}

{{/*
Set Jobs Runner enabled
Usage: (include "retool.jobRunner.enabled" .)
*/}}
{{- define "retool.jobRunner.enabled" -}}
{{- $output := "" -}}
{{- if or (gt (int (toString (.Values.replicaCount))) 1) (default false .Values.jobRunner.enabled) }}
  {{- $output = "1" -}}
{{- end -}}
{{- $output -}}
{{- end -}}

{{/*
Set Workflows enabled
Usage: (include "retool.workflows.enabled" .)
*/}}
{{- define "retool.workflows.enabled" -}}
{{- $output := "" -}}
{{- $valid_retool_version_regexp := "([0-9]+\\.[0-9]+(\\.[0-9]+)?(-[a-zA-Z0-9]+)?)" }}
{{- $semver_version_regexp := "[0-9]+\\.[0-9]+(\\.[0-9]+)?" }}
{{- $retool_version_with_workflows := ( and ( regexMatch $valid_retool_version_regexp $.Values.image.tag ) ( semverCompare ">= 3.6.11-0" ( regexFind $semver_version_regexp $.Values.image.tag ) ) ) }}
{{- if or
    (eq (toString .Values.workflows.enabled) "true")
    (eq (toString .Values.workflows.enabled) "false")
-}}
  {{- if (eq (toString .Values.workflows.enabled) "true") -}}
    {{- $output = "1" -}}
  {{- else -}}
    {{- $output = "" -}}
  {{- end -}}
{{- else if empty .Values.image.tag -}}
  {{- $output = "" -}}
{{- else if eq .Values.image.tag "latest" -}}
  {{- $output = "1" -}}
{{- else if $retool_version_with_workflows -}}
  {{- $output = "1" -}}
{{- else -}}
  {{- $output = "" -}}
{{- end -}}
{{- if (eq (toString .Values.agents.enabled) "true") -}} {{/* workflows (backend) is required to use agents */}}
  {{- $output = "1" -}}
{{- end -}}
{{- $output -}}
{{- end -}}

{{/*
Resolve whether the code-executor service should render. The code executor is a
standalone sandbox service: workflows need it, but it can also be deployed on its
own.

.Values.codeExecutor.enabled wins when explicitly set to true/false. When left
unset (null, the default) it inherits retool.workflows.enabled, preserving
back-compat: existing installs that only toggle workflows.enabled keep the same
code-executor behavior. A non-bool, non-null value is a misconfiguration and
fails loudly.
Usage: (include "retool.codeExecutor.enabled" .)
Returns "1" when enabled, "" otherwise.
*/}}
{{- define "retool.codeExecutor.enabled" -}}
{{- $enabled := (.Values.codeExecutor | default dict).enabled -}}
{{- if kindIs "invalid" $enabled -}}
  {{/* unset/null -> inherit the workflows master switch */}}
  {{- include "retool.workflows.enabled" . -}}
{{- else if kindIs "bool" $enabled -}}
  {{- if $enabled -}}1{{- end -}}
{{- else -}}
  {{- fail (printf "codeExecutor.enabled must be true, false, or unset/null (to inherit workflows.enabled); got %s" (kindOf $enabled)) -}}
{{- end -}}
{{- end -}}

{{/*
Fail loudly when workflows are enabled but the code executor is explicitly
disabled: workflows run their code on the code executor, so this combination
would deploy a broken workflows stack. Leaving codeExecutor.enabled unset (null)
is fine -- it inherits workflows.enabled.
Usage: (include "retool.codeExecutor.validateEnabled" .)
*/}}
{{- define "retool.codeExecutor.validateEnabled" -}}
{{- $enabled := (.Values.codeExecutor | default dict).enabled -}}
{{- if and (kindIs "bool" $enabled) (not $enabled) (eq (include "retool.workflows.enabled" .) "1") -}}
{{- fail "workflows are enabled but codeExecutor.enabled is false. Workflows run on the code executor, so this would deploy a broken workflows stack. Either set codeExecutor.enabled: true (or leave it null to inherit workflows.enabled), or disable workflows." -}}
{{- end -}}
{{- end -}}

{{/*
Resolve whether the shared nsjail AppArmor profile installer (ConfigMap +
DaemonSet, see apparmor_nsjail_configmap.yaml / apparmor_nsjail_daemonset.yaml)
should render. That installer is consumed by two independent components that
both switch their container.apparmor.security.beta.kubernetes.io annotation
from "unconfined" to "localhost/retool-executor" when
codeExecutor.appArmorProfileInstaller is set: the legacy code-executor (rendered
when retool.codeExecutor.enabled resolves true) and the RR js-executor (rendered
whenever rr.jsExecutor is enabled, independent of workflows). The installer
must render whenever either consumer needs it, so it is intentionally NOT
gated on retool.codeExecutor.enabled alone -- doing so would leave js-executor's
wait-for-apparmor init container waiting forever on a DaemonSet that never
gets created when code executor is disabled.
Usage: (include "retool.appArmorNsjailInstaller.enabled" .)
Returns "1" when it should render, "" otherwise.
Accepts true / "ubuntu" / "cos" as enabled values.
*/}}
{{- define "retool.appArmorNsjailInstaller.enabled" -}}
{{- $output := "" -}}
{{- if .Values.codeExecutor.appArmorProfileInstaller -}}
  {{- $jsExecutorEnabled := eq (include "retool.rr.componentEnabled" (dict "root" . "component" "jsExecutor")) "1" -}}
  {{- if or (eq (include "retool.codeExecutor.enabled" .) "1") $jsExecutorEnabled -}}
    {{- $output = "1" -}}
  {{- end -}}
{{- end -}}
{{- $output -}}
{{- end -}}

{{/*
Whether an AppArmor profile should include the "userns" rule.
Ubuntu 24.04+ kernels compile CONFIG_SECURITY_APPARMOR_RESTRICT_USERNS and
enforce kernel.apparmor_restrict_unprivileged_userns=1, so the profile must
explicitly grant userns. GKE COS kernels lack this feature and their
apparmor_parser rejects the keyword entirely.
Returns "1" on true / "ubuntu"; "" on "cos" or anything else.
Usage: (include "retool.appArmor.includeUserns" $val)
*/}}
{{- define "retool.appArmor.includeUserns" -}}
{{- if and . (ne (lower (toString .)) "cos") -}}1{{- end -}}
{{- end -}}

{{/*
Set agents enabled
Usage: (include "retool.agents.enabled" .)
*/}}
{{- define "retool.agents.enabled" -}}
{{- $output := "" -}}
{{- if (eq (toString .Values.agents.enabled) "true") -}}
  {{- $output = "1" -}}
{{- end -}}
{{- $output -}}
{{- end -}}

{{/*
Set RetoolOS worker enabled
Usage: (include "retool.retoolos.enabled" .)
*/}}
{{- define "retool.retoolos.enabled" -}}
{{- $output := "" -}}
{{- if (eq (toString .Values.retoolos.enabled) "true") -}}
  {{- $output = "1" -}}
{{- end -}}
{{- $output -}}
{{- end -}}

{{/*
Enable RetoolOS search with the RetoolOS worker unless the operator explicitly
sets a value. The same value is rendered on every process that participates in
search: the backend, Jobs Runner, and RetoolOS worker.
*/}}
{{- define "retool.retoolos.searchEnvVars" -}}
{{- if and (eq (include "retool.retoolos.enabled" .) "1") (ne (include "retool.envVarIsExplicit" (dict "root" . "name" "RETOOLOS_SEARCH_ENABLED")) "1") -}}
- name: RETOOLOS_SEARCH_ENABLED
  value: "true"
{{- end -}}
{{- end -}}

{{/*
Render Slack configuration for the backend and RetoolOS worker. Customers choose
where the Slack app credentials come from:

  - retoolos.slack.secretName: read one deployment-managed app from a Kubernetes Secret.
  - RETOOLOS_SLACK_* env vars: use the chart's generic env settings.
  - neither: let an organization admin configure the app in Retool, where its
    credentials are stored encrypted in Postgres.

You can either provide a secretName OR the explicit RETOOLOS_SLACK_* env vars but not both.
*/}}
{{- define "retool.retoolosSlack.envVars" -}}
{{- if eq (include "retool.retoolos.enabled" .) "1" -}}
{{- $slack := .Values.retoolos.slack -}}
{{- $mode := $slack.mode | default "socket" -}}
{{- if not (has $mode (list "http" "socket")) -}}
{{- fail "retoolos.slack.mode must be http or socket" -}}
{{- end -}}

{{- $slackEnvNames := list
  "RETOOLOS_SLACK_INGRESS_MODE"
  "RETOOLOS_SLACK_CLIENT_ID"
  "RETOOLOS_SLACK_CLIENT_SECRET"
  "RETOOLOS_SLACK_SIGNING_SECRET"
  "RETOOLOS_SLACK_APP_TOKEN"
-}}
{{- $hasExplicitSlackEnv := false -}}
{{- range $name := $slackEnvNames -}}
{{- if eq (include "retool.envVarIsExplicit" (dict "root" $ "name" $name)) "1" -}}
{{- $hasExplicitSlackEnv = true -}}
{{- end -}}
{{- end -}}
{{- if and $slack.secretName $hasExplicitSlackEnv -}}
{{- fail "retoolos.slack.secretName cannot be combined with RETOOLOS_SLACK_* env settings; configure Slack through one source" -}}
{{- end -}}

{{- $ingressModeIsExplicit := eq (include "retool.envVarIsExplicit" (dict "root" . "name" "RETOOLOS_SLACK_INGRESS_MODE")) "1" -}}
{{- if not $ingressModeIsExplicit -}}
- name: RETOOLOS_SLACK_INGRESS_MODE
  value: {{ $mode | quote }}
{{ end -}}
{{- with $slack.secretName -}}
- name: RETOOLOS_SLACK_CLIENT_ID
  valueFrom:
    secretKeyRef:
      name: {{ . | quote }}
      key: client-id
- name: RETOOLOS_SLACK_CLIENT_SECRET
  valueFrom:
    secretKeyRef:
      name: {{ . | quote }}
      key: client-secret
- name: RETOOLOS_SLACK_SIGNING_SECRET
  valueFrom:
    secretKeyRef:
      name: {{ . | quote }}
      key: signing-secret
{{- if eq $mode "socket" }}
- name: RETOOLOS_SLACK_APP_TOKEN
  valueFrom:
    secretKeyRef:
      name: {{ . | quote }}
      key: app-token
{{- end }}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Resolve whether an RR component (agent, jsExecutor, agentSandbox) is
enabled. Components are nested under .Values.rr (each ships as a default block
with `enabled: null`). The component's own `enabled` wins when explicitly set to
true/false; when left unset (null) it inherits the shared master switch
.Values.rr.enabled. If the component block itself is absent or explicitly nulled
it is treated as disabled (there is no config to render). A non-mapping value
(e.g. a bare bool) is a misconfiguration and fails loudly.
Usage: (include "retool.rr.componentEnabled" (dict "root" $ "component" "jsExecutor"))
Returns "1" when enabled, "" otherwise.
*/}}
{{- define "retool.rr.componentEnabled" -}}
{{- $rr := .root.Values.rr | default dict -}}
{{- $cfg := index $rr .component -}}
{{- if kindIs "invalid" $cfg -}}
  {{/* component block absent or explicitly nulled -> disabled (there is no
       config to render, so it cannot inherit the master switch on) */}}
{{- else if kindIs "map" $cfg -}}
  {{- if kindIs "invalid" $cfg.enabled -}}
    {{- if eq (toString $rr.enabled) "true" -}}1{{- end -}}
  {{- else if eq (toString $cfg.enabled) "true" -}}1{{- end -}}
{{- else -}}
  {{- fail (printf "rr.%s must be a mapping (got %s). To toggle this component set rr.%s.enabled: true|false; to inherit the rr.enabled master switch, leave rr.%s unset." .component (kindOf $cfg) .component .component) -}}
{{- end -}}
{{- end -}}

{{/*
Set RR agent worker enabled. Honors the shared RR master switch.
Usage: (include "retool.agent.enabled" .)
*/}}
{{- define "retool.agent.enabled" -}}
{{- include "retool.rr.componentEnabled" (dict "root" . "component" "agent") -}}
{{- end -}}

{{/*
Set RR git server enabled. Honors the shared RR master switch (rr.enabled)
unless rr.gitServer.enabled is set explicitly true|false.
Usage: (include "retool.gitServer.enabled" .)
*/}}
{{- define "retool.gitServer.enabled" -}}
{{- include "retool.rr.componentEnabled" (dict "root" . "component" "gitServer") -}}
{{- end -}}

{{/*
Set RR app serving layer enabled. Unlike the other rr components this does NOT
inherit rr.enabled: the serving layer needs an apps domain, wildcard DNS and a
matching certificate that only the operator can supply, so it must be opted
into explicitly (rr.appServingLayer.enabled: true). Same reasoning as mcp.
Usage: (include "retool.appServingLayer.enabled" .)
*/}}
{{- define "retool.appServingLayer.enabled" -}}
{{- $cfg := (.Values.rr | default dict).appServingLayer -}}
{{- if kindIs "map" $cfg -}}
  {{- if eq (toString $cfg.enabled) "true" -}}1{{- end -}}
{{- else if not (kindIs "invalid" $cfg) -}}
  {{- fail (printf "rr.appServingLayer must be a mapping (got %s). To enable it set rr.appServingLayer.enabled: true." (kindOf $cfg)) -}}
{{- end -}}
{{- end -}}

{{/* Global Temporal configuration */}}
{{- define "retool.temporalConfig" -}}
{{- .Values.workflows.temporal | default .Values.temporal | toYaml -}}
{{- end -}}

{{- define "retool.serviceDomain" -}}
{{- printf "%s.svc.%s" .Release.Namespace (.Values.clusterDomain | default "cluster.local") -}}
{{- end -}}

{{/*
Set Temporal frontend host
*/}}
{{- define "retool.temporal.host" -}}
{{- $temporalConfig := include "retool.temporalConfig" . | fromYaml -}}
{{- if $temporalConfig.enabled -}}
{{- $temporalConfig.host | quote -}}
{{- else -}}
{{- printf "%s-%s.%s" (include "temporal.fullname" (index .Subcharts "retool-temporal-services-helm")) "frontend" (include "retool.serviceDomain" .) -}}
{{- end -}}
{{- end -}}

{{/*
Set Temporal frontend port
*/}}
{{- define "retool.temporal.port" -}}
{{- $temporalConfig := include "retool.temporalConfig" . | fromYaml -}}
{{- if $temporalConfig.enabled -}}
{{- $temporalConfig.port | quote -}}
{{- else -}}
{{- "7233" | quote -}}
{{- end -}}
{{- end -}}

{{/*
Set Temporal namespace
*/}}
{{- define "retool.temporal.namespace" -}}
{{- $temporalConfig := include "retool.temporalConfig" . | fromYaml -}}
{{- if $temporalConfig.enabled -}}
{{- $temporalConfig.namespace | quote -}}
{{- else -}}
{{- "workflows" | quote -}}
{{- end -}}
{{- end -}}

{{/*
Returns "1" when a Temporal cluster is enabled for this deployment -- either
via the bundled retool-temporal-services-helm subchart or an external Temporal
cluster configured under .Values.workflows.temporal / .Values.temporal.
Usage: (include "retool.temporal.enabled" .)
*/}}
{{- define "retool.temporal.enabled" -}}
{{- $temporalConfig := include "retool.temporalConfig" . | fromYaml -}}
{{- if or (index .Values "retool-temporal-services-helm" "enabled") ($temporalConfig).enabled -}}1{{- end -}}
{{- end -}}

{{/*
R² orchestration backend env var. R² sandbox workflows run on either Temporal
(the code default) or pg-boss (a Postgres-backed durable job queue). When no
Temporal cluster is enabled, fall back to pg-boss so self-hosted deployments
without Temporal can still run R² tasks. Requires Retool >= 4.47.0.
Usage: {{- include "retool.r2.orchestrationBackendEnv" . | nindent 10 }}
*/}}
{{- define "retool.r2.orchestrationBackendEnv" -}}
{{- if ne (include "retool.temporal.enabled" .) "1" -}}
{{- $valid_retool_version_regexp := "([0-9]+\\.[0-9]+(\\.[0-9]+)?(-[a-zA-Z0-9]+)?)" }}
{{- $semver_version_regexp := "[0-9]+\\.[0-9]+(\\.[0-9]+)?" }}
{{- $retool_version_supports_r2_postgres := ( and ( regexMatch $valid_retool_version_regexp .Values.image.tag ) ( semverCompare ">= 4.47.0-0" ( regexFind $semver_version_regexp .Values.image.tag ) ) ) }}
{{- if $retool_version_supports_r2_postgres -}}
- name: R2_ORCHESTRATION_BACKEND
  value: "postgres"
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Set dbconnector service name
*/}}
{{- define "retool.dbconnector.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "dbconnector") }}
{{- end -}}

{{/*
Set workflow backend service name
*/}}
{{- define "retool.workflowBackend.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "workflow-backend") }}
{{- end -}}

{{/*
Set workflow worker service name
*/}}
{{- define "retool.workflowWorker.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "workflow-worker") }}
{{- end -}}

{{/*
Set code executor service name
*/}}
{{- define "retool.codeExecutor.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "code-executor") }}
{{- end -}}

{{/*
Set JS executor service name
*/}}
{{- define "retool.jsExecutor.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "js-executor") }}
{{- end -}}

{{/*
Set multiplayer service name
*/}}
{{- define "retool.multiplayer.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "multiplayer-ws") }}
{{- end -}}

{{/*
Set agent worker service name
*/}}
{{- define "retool.agentWorker.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "agent-worker") }}
{{- end -}}

{{/*
Set agent eval worker service name
*/}}
{{- define "retool.agentEvalWorker.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "agent-eval-worker") }}
{{- end -}}

{{/*
Set RetoolOS worker service name
*/}}
{{- define "retool.retoolosWorker.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "retoolos-temporal-worker") }}
{{- end -}}

{{/*
Set RR agent worker service name
*/}}
{{- define "retool.rrAgentWorker.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "r2-agent-worker") }}
{{- end -}}

{{/*
Selector labels for RR agent worker. Note changes here will require manual
deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.rrAgentWorker.selectorLabels" -}}
retoolService: {{ include "retool.rrAgentWorker.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for RR agent worker.
*/}}
{{- define "retool.rrAgentWorker.labels" -}}
app.kubernetes.io/name: {{ include "retool.rrAgentWorker.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: r2-agent-worker
{{- end }}

{{/*
Set agent sandbox base name
*/}}
{{- define "retool.agentSandbox.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "agent-sandbox") }}
{{- end -}}

{{/*
Set agent sandbox controller name
*/}}
{{- define "retool.agentSandbox.controller.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "agent-sandbox-controller") }}
{{- end -}}

{{/*
Set agent sandbox proxy name
*/}}
{{- define "retool.agentSandbox.proxy.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "agent-sandbox-proxy") }}
{{- end -}}

{{/*
Selector labels for agent sandbox (sandbox pods / headless service).
*/}}
{{- define "retool.agentSandbox.selectorLabels" -}}
retoolService: {{ include "retool.agentSandbox.name" . }}
{{- end -}}

{{/*
Extra labels for agent sandbox.
*/}}
{{- define "retool.agentSandbox.labels" -}}
app.kubernetes.io/name: {{ include "retool.agentSandbox.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: agent-sandbox
{{- end -}}

{{/*
Selector labels for agent sandbox controller.
*/}}
{{- define "retool.agentSandbox.controller.selectorLabels" -}}
retoolService: {{ include "retool.agentSandbox.controller.name" . }}
{{- end -}}

{{/*
Extra labels for agent sandbox controller.
*/}}
{{- define "retool.agentSandbox.controller.labels" -}}
app.kubernetes.io/name: {{ include "retool.agentSandbox.controller.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: controller
telemetry.retool.com/service-name: agent-sandbox-controller
{{- end -}}

{{/*
Selector labels for agent sandbox proxy.
*/}}
{{- define "retool.agentSandbox.proxy.selectorLabels" -}}
retoolService: {{ include "retool.agentSandbox.proxy.name" . }}
{{- end -}}

{{/*
Extra labels for agent sandbox proxy.
*/}}
{{- define "retool.agentSandbox.proxy.labels" -}}
app.kubernetes.io/name: {{ include "retool.agentSandbox.proxy.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: proxy
telemetry.retool.com/service-name: agent-sandbox-proxy
{{- end -}}

{{/*
Set agent sandbox npm baseline registry name
*/}}
{{- define "retool.agentSandbox.npmBaseline.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "agent-sandbox-npm-baseline") }}
{{- end -}}

{{/*
Selector labels for agent sandbox npm baseline registry.
*/}}
{{- define "retool.agentSandbox.npmBaseline.selectorLabels" -}}
retoolService: {{ include "retool.agentSandbox.npmBaseline.name" . }}
{{- end -}}

{{/*
Extra labels for agent sandbox npm baseline registry.
*/}}
{{- define "retool.agentSandbox.npmBaseline.labels" -}}
app.kubernetes.io/name: {{ include "retool.agentSandbox.npmBaseline.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: npm-baseline
telemetry.retool.com/service-name: agent-sandbox-npm-baseline
{{- end -}}

{{/*
Internal URL of the npm baseline registry Service. The backend and the agent
sandbox proxy both get it as NPM_BASELINE_REGISTRY_URL and must agree.
*/}}
{{- define "retool.agentSandbox.npmBaseline.url" -}}
{{- printf "http://%s.%s:%s" (include "retool.agentSandbox.npmBaseline.name" .) (include "retool.serviceDomain" .) (toString .Values.rr.agentSandbox.npmBaseline.port) -}}
{{- end -}}

{{/*
Internal URL for server-side callers to reach the agent sandbox proxy Service.
The fully-qualified cluster DNS name keeps this default valid even when callers
run outside the proxy Service's namespace.
*/}}
{{- define "retool.agentSandbox.proxyUrl" -}}
{{- .Values.rr.agentSandbox.proxyUrl | default (printf "http://%s.%s:%s" (include "retool.agentSandbox.proxy.name" .) (include "retool.serviceDomain" .) (toString .Values.rr.agentSandbox.proxy.port)) -}}
{{- end -}}

{{/*
Agent sandbox proxy env var for server-side callers. Keep this separate from
AGENT_*_FRONTEND_WS_PROXY_DOMAIN, which is browser-facing public config.
*/}}
{{- define "retool.agentSandbox.proxyEnvVars" -}}
{{- if eq (include "retool.rr.componentEnabled" (dict "root" . "component" "agentSandbox")) "1" }}
- name: AGENT_SANDBOX_PROXY_INGRESS_DOMAIN
  value: {{ include "retool.agentSandbox.proxyUrl" . | quote }}
{{- end }}
{{- end -}}

{{/*
HTTP_PROXY, HTTPS_PROXY and NO_PROXY (either case) from env, environmentSecrets and
environmentVariables, so the agent sandbox proxy reaches public hosts through the same
proxy as the rest of Retool. Only these names are copied, not the rest of the user's env.
*/}}
{{- define "retool.agentSandbox.httpProxyEnv" -}}
{{- $env := .Values.env | default dict -}}
{{- range $name := list "HTTP_PROXY" "HTTPS_PROXY" "NO_PROXY" "http_proxy" "https_proxy" "no_proxy" }}
{{- if hasKey $env $name }}
{{- include "retool.env" (dict $name (get $env $name)) }}
{{- end }}
{{- range $.Values.environmentSecrets }}
{{- if eq .name $name }}
- name: {{ .name }}
  valueFrom:
    secretKeyRef:
      name: {{ .secretKeyRef.name }}
      key: {{ .secretKeyRef.key }}
{{- end }}
{{- end }}
{{- range $.Values.environmentVariables }}
{{- if eq .name $name }}
{{ list . | toYaml | trim }}
{{- end }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Validate that an enabled agent sandbox has its required secrets supplied. The
controller and proxy fail to boot without a Postgres connection and a JWT
public key, and the Retool backend needs the JWT private key to sign sandbox
tokens. Each may come from a plaintext value, the per-key existing-secret refs,
or the catch-all externalSecret.name. No-op when agentSandbox is disabled.
*/}}
{{- define "retool.agentSandbox.validateSecrets" -}}
{{- if eq (include "retool.rr.componentEnabled" (dict "root" . "component" "agentSandbox")) "1" -}}
{{- $as := .Values.rr.agentSandbox -}}
{{- $ext := $as.externalSecret.name -}}
{{- $explicitPg := or $as.postgres.url $as.postgres.urlSecretName $as.postgres.host -}}
{{- if not $explicitPg -}}
{{- /* No explicit source: inherit the backend's Postgres connection. */ -}}
{{- if not (include "retool.postgresql.host" . | trimAll "\"") -}}
{{- fail "agentSandbox.enabled defaults to reusing the backend's Postgres connection, but config.postgresql resolved no host. Set agentSandbox.postgres.url / .host / .urlSecretName (point .urlSecretName at your externalSecret to reuse its postgres-url key; externalSecret.name alone only covers the JWT/encryption keys), or configure config.postgresql." -}}
{{- end -}}
{{- if not (or .Values.postgresql.enabled .Values.config.postgresql.passwordSecretName (eq (include "shouldIncludeConfigSecretsEnvVars" . | trim) "1")) -}}
{{- fail "agentSandbox.postgres is unset so it would inherit the backend's Postgres password, but that password is supplied via external secrets (envFrom) and cannot be referenced from a separate pod. Set agentSandbox.postgres.url / .urlSecretName / .host (+ passwordSecretName) -- .urlSecretName can point at your externalSecret's postgres-url key (externalSecret.name alone only covers the JWT/encryption keys)." -}}
{{- end -}}
{{- end -}}
{{- if $as.postgres.host -}}
{{- if not (and $as.postgres.user $as.postgres.database) -}}
{{- fail "agentSandbox.postgres.host is set, so postgres.user and postgres.database are also required to assemble the DSN." -}}
{{- end -}}
{{- if not (or $as.postgres.password $as.postgres.passwordSecretName) -}}
{{- fail "agentSandbox.postgres.host is set, so a password is required: set postgres.password or postgres.passwordSecretName. For a passwordless connection (e.g. IAM/trust auth), supply the full connection string via postgres.url or postgres.urlSecretName instead." -}}
{{- end -}}
{{- /*
  user and database are embedded verbatim in the assembled DSN, so reject the
  characters that would break URL parsing. '@' is allowed in user (managed
  services like Azure use user@servername; the parser splits on the last '@'),
  but ':' '/' and whitespace would be mis-parsed as a password/host/path. For
  values needing other characters, supply a full DSN via postgres.url or
  postgres.urlSecretName instead.
*/}}
{{- if regexMatch "[\\s:/?#]" ($as.postgres.user | toString) -}}
{{- fail "agentSandbox.postgres.user contains a character that breaks DSN assembly (whitespace, : / ? #). '@' is fine (e.g. Azure user@server); otherwise supply a full DSN via agentSandbox.postgres.url or postgres.urlSecretName." -}}
{{- end -}}
{{- if regexMatch "[\\s:/?#]" ($as.postgres.database | toString) -}}
{{- fail "agentSandbox.postgres.database contains a character that breaks DSN assembly (whitespace, : / ? #); supply a full DSN via agentSandbox.postgres.url or postgres.urlSecretName." -}}
{{- end -}}
{{- end -}}
{{- if not (or $as.jwtPublicKey $ext) -}}
{{- fail "agentSandbox.enabled requires a JWT public key. Set agentSandbox.jwtPublicKey or agentSandbox.externalSecret.name." -}}
{{- end -}}
{{- if not (or $as.jwtPrivateKey $ext) -}}
{{- fail "agentSandbox.enabled requires a JWT private key (the backend signs sandbox tokens with it). Set agentSandbox.jwtPrivateKey or agentSandbox.externalSecret.name." -}}
{{- end -}}
{{- if not (or $as.encryptionKey $ext) -}}
{{- fail "agentSandbox.enabled requires an encryption key: the proxy derives the sandbox-iframe asset-token HMAC key from it and throws when serving a sandbox without it, and the backend must use the same value. Set agentSandbox.encryptionKey (64 hex chars, openssl rand -hex 32) or agentSandbox.externalSecret.name (with an encryption-key entry)." -}}
{{- end -}}
{{- $npm := $as.proxy.npmRegistry -}}
{{- if not (has $npm.authMode (list "bearer" "none")) -}}
{{- fail (printf "agentSandbox.proxy.npmRegistry.authMode must be \"bearer\" or \"none\" (got %q). The proxy rejects any other value at startup." $npm.authMode) -}}
{{- end -}}
{{- if $npm.url -}}
{{- if and $npm.authTokenSecret.name (not $npm.authTokenSecret.key) -}}
{{- fail "agentSandbox.proxy.npmRegistry.authTokenSecret.name is set without .key, which would render an empty secretKeyRef and leave the proxy unable to start. Set .key to the entry holding the registry token." -}}
{{- end -}}
{{- if and $npm.authToken $npm.authTokenSecret.name -}}
{{- fail "agentSandbox.proxy.npmRegistry sets both authToken and authTokenSecret. The inline value wins and the Secret is never read, so the proxy would use a credential you may not have intended. Set exactly one." -}}
{{- end -}}
{{- if and (eq $npm.authMode "bearer") (not (or $npm.authToken $npm.authTokenSecret.name $npm.authTokenFile)) -}}
{{- fail "agentSandbox.proxy.npmRegistry.url is set with authMode \"bearer\" but no credential. The proxy fails closed, so every package install would 503. Supply authToken / authTokenSecret / authTokenFile, or set authMode: none for a registry that allows anonymous reads." -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Render the AGENT_SANDBOX_POSTGRES_URL env entry for the controller/proxy (plus a
PGPASSWORD entry when assembling from fields). validateSecrets guarantees one of
these applies, in order: postgres.url -> postgres.host -> postgres.urlSecretName
-> inherit the backend's config.postgresql connection (the default when nothing
agent-specific is set; the inherited DSN also carries sslmode=no-verify when the
backend uses SSL). externalSecret.name covers only the JWT/encryption keys
-- it never sources Postgres. To read a DSN from that same secret, point
postgres.urlSecretName at it (its postgres-url key is the urlSecretKey default).

For the host path the password is passed via PGPASSWORD rather than embedded in
the URL: node-postgres reads PGPASSWORD when the connection string omits the
password, so it needs no URL escaping. PGPASSWORD is process-global but safe
here because the controller/proxy open exactly one Postgres connection. user and
database are embedded verbatim (percent-encoding doesn't round-trip here -- the
parser decodes userinfo before splitting on ':', and runs the path through
decodeURI); validateSecrets instead rejects the characters that would break
parsing. An Azure-style "user@servername" is fine -- the parser splits on the
last '@'.
Usage: {{- include "retool.agentSandbox.postgresUrlEnv" . | nindent 12 }}
*/}}
{{- define "retool.agentSandbox.postgresUrlEnv" -}}
{{- $pg := .Values.rr.agentSandbox.postgres -}}
{{- if $pg.url }}
- name: AGENT_SANDBOX_POSTGRES_URL
  value: {{ $pg.url | quote }}
{{- else if $pg.host }}
{{- $port := $pg.port | default 5432 -}}
{{- if $pg.passwordSecretName }}
- name: PGPASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ $pg.passwordSecretName }}
      key: {{ $pg.passwordSecretKey | default "password" }}
{{- else if $pg.password }}
- name: PGPASSWORD
  value: {{ $pg.password | quote }}
{{- end }}
- name: AGENT_SANDBOX_POSTGRES_URL
  value: {{ printf "postgres://%s@%s:%v/%s" $pg.user $pg.host $port $pg.database | quote }}
{{- else if $pg.urlSecretName }}
- name: AGENT_SANDBOX_POSTGRES_URL
  valueFrom:
    secretKeyRef:
      name: {{ $pg.urlSecretName }}
      key: {{ $pg.urlSecretKey | default "postgres-url" }}
{{- /*
  The DSN may omit the password; supply it separately via passwordSecretName so
  an auto-rotated password (e.g. the backend's RDS secret) isn't duplicated into
  the DSN secret. node-postgres reads PGPASSWORD when the URL omits the password.
*/}}
{{- if $pg.passwordSecretName }}
- name: PGPASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ $pg.passwordSecretName }}
      key: {{ $pg.passwordSecretKey | default "password" }}
{{- end }}
{{- else }}
{{- /*
  Default: inherit the backend's Postgres connection (config.postgresql or the
  postgresql subchart) -- same instance/database, separate schema. The password
  is sourced from the same secret the backend uses; this block mirrors the
  POSTGRES_PASSWORD secretKeyRef in deployment_backend.yaml. validateSecrets
  rejects the one combination this can't reach (external-secrets mode with no
  discrete password key).
*/}}
- name: PGPASSWORD
  valueFrom:
    secretKeyRef:
      {{- if .Values.postgresql.enabled }}
      name: {{ template "retool.postgresql.fullname" . }}
      {{- if eq .Values.postgresql.auth.username "postgres" }}
      key: postgres-password
      {{- else }}
      key: password
      {{- end }}
      {{- else if .Values.config.postgresql.passwordSecretName }}
      name: {{ .Values.config.postgresql.passwordSecretName }}
      key: {{ .Values.config.postgresql.passwordSecretKey | default "postgresql-password" }}
      {{- else }}
      name: {{ template "retool.fullname" . }}
      key: postgresql-password
      {{- end }}
{{- /* inherit the backend's SSL too (mirror POSTGRES_SSL_ENABLED) */}}
{{- $sslSuffix := ternary "?sslmode=no-verify" "" (eq (include "retool.postgresql.ssl_enabled" . | trimAll "\"") "true") }}
- name: AGENT_SANDBOX_POSTGRES_URL
  value: {{ printf "postgres://%s@%s:%s/%s%s" (include "retool.postgresql.user" . | trimAll "\"") (include "retool.postgresql.host" . | trimAll "\"") (include "retool.postgresql.port" . | trimAll "\"" | default "5432") (include "retool.postgresql.database" . | trimAll "\"") $sslSuffix | quote }}
{{- end }}
{{- end -}}

{{/*
Effective port for the agent-sandbox Postgres egress rules, mirroring
postgresUrlEnv's precedence so the policy always matches the port the
pods dial: postgres.port for the fields path (postgres.host set), the
inherited backend port on the inherit path, and networkPolicy.postgresPort
for DSNs (postgres.url / urlSecretName) whose port Helm cannot read.
Usage: {{ include "retool.agentSandbox.postgresEgressPort" . }}
*/}}
{{- define "retool.agentSandbox.postgresEgressPort" -}}
{{- $as := .Values.rr.agentSandbox -}}
{{- if $as.postgres.url -}}
{{- $as.networkPolicy.postgresPort -}}
{{- else if $as.postgres.host -}}
{{- $as.postgres.port | default 5432 -}}
{{- else if $as.postgres.urlSecretName -}}
{{- $as.networkPolicy.postgresPort -}}
{{- else -}}
{{- include "retool.postgresql.port" . | trimAll "\"" | default "5432" -}}
{{- end -}}
{{- end -}}

{{/*
Postgres egress rules shared by the agent-sandbox controller and proxy
NetworkPolicies. Rules add together, so a blanket any-address rule would
defeat blockedRanges on the Postgres port. Selection order:
  - postgresAllowAny -> any destination (escape hatch for urlSecretName DSNs)
  - inherited in-cluster subchart (postgres.url/host/urlSecretName unset,
    postgresql.enabled) -> automatic podSelector rule
  - postgresAllowlist -> CIDR strings or podSelector/namespaceSelector maps
Usage: {{- include "retool.agentSandbox.postgresEgressRules" . | nindent 4 }}
*/}}
{{- define "retool.agentSandbox.postgresEgressRules" -}}
{{- $as := .Values.rr.agentSandbox -}}
{{- $pg := $as.postgres -}}
{{- $port := include "retool.agentSandbox.postgresEgressPort" . -}}
{{- if $as.networkPolicy.postgresPort }}
{{- if $as.networkPolicy.postgresAllowAny }}
- to:
    - ipBlock:
        cidr: 0.0.0.0/0
  ports:
    - port: {{ $port }}
      protocol: TCP
- to:
    - ipBlock:
        cidr: ::/0
  ports:
    - port: {{ $port }}
      protocol: TCP
{{- else }}
{{- if and (not $pg.url) (not $pg.host) (not $pg.urlSecretName) .Values.postgresql.enabled }}
- to:
    - podSelector:
        matchLabels:
          app.kubernetes.io/name: postgresql
          app.kubernetes.io/instance: {{ .Release.Name }}
  ports:
    - port: {{ $port }}
      protocol: TCP
{{- end }}
{{- if $as.networkPolicy.postgresAllowlist }}
{{- $peers := list -}}
{{- range $as.networkPolicy.postgresAllowlist }}
{{- if kindIs "string" . }}
{{- $peers = append $peers (dict "ipBlock" (dict "cidr" .)) }}
{{- else }}
{{- $peers = append $peers . }}
{{- end }}
{{- end }}
- to:
{{- toYaml $peers | nindent 4 }}
  ports:
    - port: {{ $port }}
      protocol: TCP
{{- end }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Returns 1 when the agent-sandbox NetworkPolicy is on but the controller/proxy
have no allowed egress to Postgres (external/secret DSN, empty allowlist,
no escape hatch). Renders a NOTES.txt warning.
Usage: {{- if eq (include "retool.agentSandbox.postgresEgressMissing" .) "1" }}
*/}}
{{- define "retool.agentSandbox.postgresEgressMissing" -}}
{{- $as := .Values.rr.agentSandbox -}}
{{- $pg := $as.postgres -}}
{{- if and $as.networkPolicy.enabled $as.networkPolicy.postgresPort (not $as.networkPolicy.postgresAllowAny) (not $as.networkPolicy.postgresAllowlist) (not (and (not $pg.url) (not $pg.host) (not $pg.urlSecretName) .Values.postgresql.enabled)) -}}
1{{- end -}}
{{- end -}}

{{/*
DNS egress rule shared by the agent-sandbox, controller, and proxy
NetworkPolicies. Destinations are the dnsSelector pods plus any dnsCidrs.
dnsCidrs covers resolvers that are not kube-dns pods, e.g. NodeLocal DNSCache
(common on GKE), which answers on the node at the kube-dns ClusterIP and so
never matches dnsSelector. With neither set, DNS is allowed to any destination.
Usage: {{- include "retool.agentSandbox.dnsEgressRules" . | nindent 4 }}
*/}}
{{- define "retool.agentSandbox.dnsEgressRules" -}}
{{- $np := .Values.rr.agentSandbox.networkPolicy -}}
{{- $peers := list -}}
{{- with $np.dnsSelector }}
{{- $peer := dict -}}
{{- with .namespaceSelector }}{{- $_ := set $peer "namespaceSelector" . -}}{{- end }}
{{- with .podSelector }}{{- $_ := set $peer "podSelector" . -}}{{- end }}
{{- if $peer }}{{- $peers = append $peers $peer -}}{{- end }}
{{- end }}
{{- range $np.dnsCidrs }}
{{- $peers = append $peers (dict "ipBlock" (dict "cidr" .)) -}}
{{- end }}
{{- if $peers -}}
- to:
{{- toYaml $peers | nindent 4 }}
  ports:
{{- else -}}
- ports:
{{- end }}
    - port: 53
      protocol: UDP
    - port: 53
      protocol: TCP
{{- end -}}

{{/*
Ingress peers for the agent-sandbox controller and proxy: every Retool
workload that renders retool.agentSandbox.backendEnvVars (backend, workflow
backend, jobs-runner, Temporal workers), plus networkPolicy.extraIngressFrom.
Agent workflows run their /assign and proxy calls from the workers, not the
backend. Selectors for components that are not deployed match no pods, so
all are listed unconditionally. Sandbox pods are deliberately excluded.
Usage: {{- include "retool.agentSandbox.callerPeers" . | nindent 8 }}
*/}}
{{- define "retool.agentSandbox.callerPeers" -}}
- podSelector:
    matchLabels:
      {{- include "retool.selectorLabels" . | nindent 6 }}
- podSelector:
    matchLabels:
      {{- include "retool.workflowBackend.selectorLabels" . | nindent 6 }}
- podSelector:
    matchLabels:
      app.kubernetes.io/name: {{ include "retool.name" . }}-jobs-runner
      app.kubernetes.io/instance: {{ .Release.Name }}
{{- range list "workflowWorker" "agentWorker" "agentEvalWorker" "rrAgentWorker" }}
- podSelector:
    matchLabels:
      {{- include (printf "retool.%s.selectorLabels" .) $ | nindent 6 }}
{{- end }}
{{- with .Values.rr.agentSandbox.networkPolicy.extraIngressFrom }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{/*
Agent sandbox env vars for the Retool backend, workflow backend, and workers.
Outputs env entries that tell the backend how to reach the agent sandbox services.
Usage: {{- include "retool.agentSandbox.backendEnvVars" . | nindent 10 }}
*/}}
{{- define "retool.agentSandbox.backendEnvVars" -}}
{{- if eq (include "retool.rr.componentEnabled" (dict "root" . "component" "agentSandbox")) "1" }}
{{- $defaultSecretName := .Values.rr.agentSandbox.externalSecret.name | default (include "retool.agentSandbox.name" .) -}}
- name: RR_AGENT_PUBSUB_BACKEND
  value: "postgres"
{{ include "retool.r2.orchestrationBackendEnv" . }}
- name: AGENT_SANDBOX_CONTROLLER_INGRESS_DOMAIN
  value: {{ .Values.rr.agentSandbox.controllerUrl | default (printf "http://%s.%s:%s" (include "retool.agentSandbox.controller.name" .) (include "retool.serviceDomain" .) (toString .Values.rr.agentSandbox.controller.port)) | quote }}
{{- include "retool.agentSandbox.proxyEnvVars" . }}
{{- if (.Values.rr.agentSandbox.npmBaseline).enabled }}
{{- /* Turns on lockfile alignment in sandboxes this backend provisions. */}}
- name: NPM_BASELINE_REGISTRY_URL
  value: {{ include "retool.agentSandbox.npmBaseline.url" . | quote }}
{{- end }}
{{- if .Values.rr.agentSandbox.frontendWsProxyDomain }}
- name: AGENT_SANDBOX_FRONTEND_WS_PROXY_DOMAIN
  value: {{ .Values.rr.agentSandbox.frontendWsProxyDomain | quote }}
{{- end }}
{{- with include "retool.agentSandbox.frontendWildcardDomain" . }}
- name: AGENT_SANDBOX_FRONTEND_WILDCARD_DOMAIN
  value: {{ . | quote }}
{{- end }}
{{- if .Values.rr.agentSandbox.jwtPrivateKey }}
- name: AGENT_SANDBOX_JWT_PRIVATE_KEY
  value: {{ .Values.rr.agentSandbox.jwtPrivateKey | quote }}
{{- else if .Values.rr.agentSandbox.externalSecret.name }}
- name: AGENT_SANDBOX_JWT_PRIVATE_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $defaultSecretName }}
      key: jwt-private-key
{{- end }}
{{- if .Values.rr.agentSandbox.jwtPublicKey }}
- name: AGENT_SANDBOX_JWT_PUBLIC_KEY
  value: {{ .Values.rr.agentSandbox.jwtPublicKey | quote }}
{{- else if .Values.rr.agentSandbox.externalSecret.name }}
- name: AGENT_SANDBOX_JWT_PUBLIC_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $defaultSecretName }}
      key: jwt-public-key
{{- end }}
{{- if .Values.rr.agentSandbox.encryptionKey }}
- name: AGENT_SANDBOX_ENCRYPTION_KEY
  value: {{ .Values.rr.agentSandbox.encryptionKey | quote }}
{{- else if .Values.rr.agentSandbox.externalSecret.name }}
- name: AGENT_SANDBOX_ENCRYPTION_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $defaultSecretName }}
      key: encryption-key
{{- end }}
{{- end }}
{{- end -}}

{{/*
Return the MCP server Service name.
*/}}
{{- define "retool.mcp.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "mcp") }}
{{- end -}}

{{/*
Set backend internal service name
*/}}
{{- define "retool.backendInternal.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "backend-internal") }}
{{- end -}}

{{/*
Set git server deployment/service name (only used when rr.gitServer.separate is enabled)
*/}}
{{- define "retool.gitServer.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "git-server") }}
{{- end -}}

{{/*
Set app serving layer deployment/service name (only used when rr.appServingLayer is enabled)
*/}}
{{- define "retool.appServingLayer.name" -}}
{{ include "retool.fullnameWithSuffix" (list . "app-serving-layer") }}
{{- end -}}

{{/*
Selector labels for the separate app serving layer Deployment. Note changes here will
require manual deployment recreation and incur downtime, so should be avoided.
*/}}
{{- define "retool.appServingLayer.selectorLabels" -}}
retoolService: {{ include "retool.appServingLayer.name" . }}
{{- end }}

{{/*
Extra (non-selector) labels for the app serving layer.
*/}}
{{- define "retool.appServingLayer.labels" -}}
app.kubernetes.io/name: {{ include "retool.appServingLayer.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
telemetry.retool.com/service-name: rr-app-serving-layer
{{- end }}

{{/*
Port the app serving layer listens on (RR_APP_SERVING_LAYER_SERVER_PORT) and exposes
via its service. Matches the backend default. rr.gitServer.separate.port defaults to the
same number without colliding: that git server has its own pod, and the in-process one uses 3020.
*/}}
{{- define "retool.appServingLayer.port" -}}
{{- (.Values.rr.appServingLayer | default dict).port | default 3010 -}}
{{- end -}}

{{/*
Truthy when the app serving layer runs in its own deployment
(rr.appServingLayer.separate.enabled). Otherwise it runs in-process on the main backend.
*/}}
{{- define "retool.appServingLayer.separateEnabled" -}}
{{- if and (include "retool.appServingLayer.enabled" .) (.Values.rr.appServingLayer.separate | default dict).enabled -}}
1
{{- end -}}
{{- end -}}

{{/*
Domain published R2 apps are served under (RR_APP_DOMAIN), e.g. apps.retool.example.com.
Read by the serving layer to resolve a request hostname to an app, and by the main
backend to build published-app URLs.
*/}}
{{- define "retool.appServingLayer.domain" -}}
{{- $asl := .Values.rr.appServingLayer | default dict -}}
{{- $domain := required "Please set a value for .Values.rr.appServingLayer.domain when the app serving layer is enabled" $asl.domain -}}
{{- include "retool.validateHostname" (dict "key" "rr.appServingLayer.domain" "value" $domain) -}}
{{- $domain -}}
{{- end -}}

{{/*
RR_APP_DOMAIN for every workload that builds or resolves published-app URLs: the main
backend (which runs the serving layer unless separate.enabled), the separate serving
layer, the standalone git server (CLI preview links), and the jobs runner (Source Control
sync and the space hostname ID backfill).
Usage: {{- include "retool.appServingLayer.domainEnv" . | nindent 10 }}
*/}}
{{- define "retool.appServingLayer.domainEnv" -}}
{{- if include "retool.appServingLayer.enabled" . }}
- name: RR_APP_DOMAIN
  value: {{ include "retool.appServingLayer.domain" . | quote }}
{{- end }}
{{- end -}}

{{/*
RR_PUBLIC_APPS_RATE_LIMITING_ENABLED for the workloads that serve public-app requests:
the main backend (which runs the serving layer unless separate.enabled) and the separate
serving layer. Front-door rate limits for public (no session cookie) R2 app requests.
On by default; rr.appServingLayer.publicRateLimiting.enabled=false turns it off. The
limits themselves are set with environmentVariables, and are counted in memory per
backend process, so the effective ceiling scales with the number of node processes.
Usage: {{- include "retool.appServingLayer.publicRateLimitingEnv" . | nindent 10 }}
*/}}
{{- define "retool.appServingLayer.publicRateLimitingEnv" -}}
{{- if include "retool.appServingLayer.enabled" . }}
{{- $prl := ((.Values.rr.appServingLayer | default dict).publicRateLimiting | default dict) -}}
- name: RR_PUBLIC_APPS_RATE_LIMITING_ENABLED
  value: {{ not (eq (toString $prl.enabled) "false") | quote }}
{{- end }}
{{- end -}}

{{/*
Fails the render unless value is a lowercase hostname. The backend and the agent-sandbox
proxy compare these domains against the request Host header, which browsers lowercase, so
a scheme, port, path, uppercase letter, or trailing dot would never match.
Usage: (include "retool.validateHostname" (dict "key" "rr.x.domain" "value" $domain))
*/}}
{{- define "retool.validateHostname" -}}
{{- if not (regexMatch "^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$" (toString .value)) -}}
{{- fail (printf "%s must be a lowercase hostname with no scheme, port, path, or trailing dot (got %q), e.g. apps.retool.example.com" .key (toString .value)) -}}
{{- end -}}
{{- end -}}

{{/*
Root domain for per-sandbox editor origins (sandbox-<id>.<root>), or empty when
unset. rr.agentSandbox.frontendWildcardDomain wins; otherwise
rr.agentSandbox.wildcardSandboxes derives sandboxes.<rr.appServingLayer.domain>.
Usage: (include "retool.agentSandbox.frontendWildcardDomain" .)
*/}}
{{- define "retool.agentSandbox.frontendWildcardDomain" -}}
{{- $as := .Values.rr.agentSandbox | default dict -}}
{{- if $as.frontendWildcardDomain -}}
{{- include "retool.validateHostname" (dict "key" "rr.agentSandbox.frontendWildcardDomain" "value" $as.frontendWildcardDomain) -}}
{{- $as.frontendWildcardDomain -}}
{{- else if eq (toString $as.wildcardSandboxes) "true" -}}
{{- if not (include "retool.appServingLayer.enabled" .) -}}
{{- fail "rr.agentSandbox.wildcardSandboxes puts sandboxes at sandboxes.<rr.appServingLayer.domain>, so it needs rr.appServingLayer enabled with a domain. To use a different sandbox domain, set rr.agentSandbox.frontendWildcardDomain instead." -}}
{{- end -}}
{{- printf "sandboxes.%s" (include "retool.appServingLayer.domain" .) -}}
{{- end -}}
{{- end -}}

{{/*
Returns "1" when the git server should run as its own deployment/service
(rr.gitServer.enabled AND rr.gitServer.separate.enabled), empty otherwise.
*/}}
{{- define "retool.gitServer.separateEnabled" -}}
{{- if and (eq (include "retool.gitServer.enabled" .) "1") (.Values.rr.gitServer.separate | default dict).enabled -}}
1
{{- end -}}
{{- end -}}

{{/*
Port the standalone git server listens on (RR_GIT_SERVER_PORT) and exposes via its service.
*/}}
{{- define "retool.gitServer.port" -}}
{{- (.Values.rr.gitServer.separate | default dict).port | default 3010 -}}
{{- end -}}

{{/*
In-cluster URL of the standalone git server service, e.g. http://<fullname>-git-server:3010
(truncated to fit Kubernetes' 63-character DNS label limit when needed).
Used to point the MCP server (and any other consumer) at the split-out git server.
*/}}
{{- define "retool.gitServer.url" -}}
http://{{ template "retool.gitServer.name" . }}.{{ include "retool.serviceDomain" . }}:{{ include "retool.gitServer.port" . }}
{{- end -}}

{{/*
Render the canonical RR blob-storage configuration. RetoolOS can safely share
the store used by Git and snapshots because it puts its objects under the
`retoolos/` prefix.

Emits nothing when no rr.blobStorage provider is configured. In that case,
operators can still supply RR_BLOB_STORAGE_PROVIDER and RR_DEFAULT_* directly
through the generic environment settings.
*/}}
{{- define "retool.blobStorage.envVars" -}}
{{- $bs := .Values.rr.blobStorage | default dict }}
{{- if $bs.s3 }}
- name: RR_BLOB_STORAGE_PROVIDER
  value: "s3"
- name: RR_DEFAULT_S3_BUCKET
  value: {{ $bs.s3.bucket | quote }}
{{- if $bs.s3.region }}
- name: RR_DEFAULT_S3_REGION
  value: {{ $bs.s3.region | quote }}
{{- end }}
{{- if $bs.s3.endpoint }}
- name: RR_DEFAULT_S3_ENDPOINT
  value: {{ $bs.s3.endpoint | quote }}
{{- end }}
{{- if $bs.s3.accessKeyId }}
- name: RR_DEFAULT_S3_ACCESS_KEY_ID
  value: {{ $bs.s3.accessKeyId | quote }}
{{- end }}
{{- if $bs.s3.secretAccessKeySecretName }}
- name: RR_DEFAULT_S3_SECRET_ACCESS_KEY
  valueFrom:
    secretKeyRef:
      name: {{ $bs.s3.secretAccessKeySecretName }}
      key: {{ $bs.s3.secretAccessKeySecretKey | default "secret-access-key" }}
{{- else if $bs.s3.secretAccessKey }}
- name: RR_DEFAULT_S3_SECRET_ACCESS_KEY
  value: {{ $bs.s3.secretAccessKey | quote }}
{{- end }}
{{- else if $bs.gcs }}
- name: RR_BLOB_STORAGE_PROVIDER
  value: "gcs"
- name: RR_DEFAULT_GCS_BUCKET
  value: {{ $bs.gcs.bucket | quote }}
{{- if $bs.gcs.credentialsSecretName }}
- name: RR_DEFAULT_GCS_CREDENTIALS
  valueFrom:
    secretKeyRef:
      name: {{ $bs.gcs.credentialsSecretName }}
      key: {{ $bs.gcs.credentialsSecretKey | default "credentials.json" }}
{{- else if $bs.gcs.credentials }}
- name: RR_DEFAULT_GCS_CREDENTIALS
  value: {{ $bs.gcs.credentials | quote }}
{{- end }}
{{- else if $bs.azure }}
- name: RR_BLOB_STORAGE_PROVIDER
  value: "azure"
- name: RR_DEFAULT_AZURE_CONTAINER
  value: {{ $bs.azure.container | quote }}
{{- if $bs.azure.connectionStringSecretName }}
- name: RR_DEFAULT_AZURE_CONNECTION_STRING
  valueFrom:
    secretKeyRef:
      name: {{ $bs.azure.connectionStringSecretName }}
      key: {{ $bs.azure.connectionStringSecretKey | default "connection-string" }}
{{- else if $bs.azure.connectionString }}
- name: RR_DEFAULT_AZURE_CONNECTION_STRING
  value: {{ $bs.azure.connectionString | quote }}
{{- else if $bs.azure.accountUrl }}
- name: RR_DEFAULT_AZURE_ACCOUNT_URL
  value: {{ $bs.azure.accountUrl | quote }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Render Git server settings shared by the in-process and standalone servers.
*/}}
{{- define "retool.gitServer.commonEnv" -}}
{{- if .Values.rr.gitServer.repackThreshold }}
- name: RR_GIT_REPACK_THRESHOLD
  value: {{ .Values.rr.gitServer.repackThreshold | quote }}
{{- end }}
{{- end -}}

{{/*
Returns "1" when blob storage is configured to authenticate keyless -- i.e. a
provider block is set but its static credential is omitted, so the backend
resolves credentials from the pod's own identity (S3 IRSA / instance profile,
GCS Workload Identity, Azure managed identity) rather than a baked-in key.
Empty otherwise (no provider, or a static credential is present).
*/}}
{{- define "retool.blobStorage.keyless" -}}
{{- $bs := .Values.rr.blobStorage | default dict -}}
{{- if $bs.s3 -}}
{{- if not (or $bs.s3.accessKeyId $bs.s3.secretAccessKey $bs.s3.secretAccessKeySecretName) -}}1{{- end -}}
{{- else if $bs.gcs -}}
{{- if not (or $bs.gcs.credentials $bs.gcs.credentialsSecretName) -}}1{{- end -}}
{{- else if $bs.azure -}}
{{- if and $bs.azure.accountUrl (not (or $bs.azure.connectionString $bs.azure.connectionStringSecretName)) -}}1{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Returns "1" when the backend metadata-egress NetworkPolicy should be rendered.
networkPolicy.blockCloudMetadataEgress is tri-state: an explicit bool forces
on/off; null (default) auto-enables only when blob storage is keyless -- in that
mode credentials come from a projected token file + the provider STS/IAM
endpoint, never the metadata service, so blocking metadata is safe. Left off for
non-keyless setups, which may legitimately read credentials from the metadata
endpoint (e.g. an IAM-role data source using the instance profile).
*/}}
{{- define "retool.networkPolicy.blockMetadata.enabled" -}}
{{- $v := (.Values.networkPolicy | default dict).blockCloudMetadataEgress -}}
{{- if kindIs "bool" $v -}}
{{- if $v -}}1{{- end -}}
{{- else -}}
{{- include "retool.blobStorage.keyless" . -}}
{{- end -}}
{{- end -}}

{{/*
Returns "1" when the git server is enabled but blob storage is misconfigured --
i.e. NOT exactly one of rr.blobStorage.s3/gcs/azure is set (zero or 2+). Skipped
when the user has plumbed RR_BLOB_STORAGE_PROVIDER / RR_DEFAULT_*_* in directly
via env/environmentVariables/environmentSecrets (treated as an opt-out from the
first-class blobStorage config). Empty when gitServer is disabled or blob storage
is configured. Does NOT consider skipBlobStorageValidation -- that flag only
decides whether this is fatal (validateBlobStorage) or a NOTES.txt warning.
*/}}
{{- define "retool.gitServer.blobStorageMisconfigured" -}}
{{- if eq (include "retool.gitServer.enabled" .) "1" -}}
{{- $hasDirectEnv := false -}}
{{- range $name, $value := .Values.env -}}
{{- if or (hasPrefix "RR_DEFAULT_" $name) (eq $name "RR_BLOB_STORAGE_PROVIDER") -}}
{{- $hasDirectEnv = true -}}
{{- end -}}
{{- end -}}
{{- range .Values.environmentVariables -}}
{{- if or (hasPrefix "RR_DEFAULT_" .name) (eq .name "RR_BLOB_STORAGE_PROVIDER") -}}
{{- $hasDirectEnv = true -}}
{{- end -}}
{{- end -}}
{{- range .Values.environmentSecrets -}}
{{- if or (hasPrefix "RR_DEFAULT_" .name) (eq .name "RR_BLOB_STORAGE_PROVIDER") -}}
{{- $hasDirectEnv = true -}}
{{- end -}}
{{- end -}}
{{- if not $hasDirectEnv -}}
{{- $bs := .Values.rr.blobStorage | default dict -}}
{{- $providers := list -}}
{{- if $bs.s3 }}{{ $providers = append $providers "s3" }}{{ end -}}
{{- if $bs.gcs }}{{ $providers = append $providers "gcs" }}{{ end -}}
{{- if $bs.azure }}{{ $providers = append $providers "azure" }}{{ end -}}
{{- if ne (len $providers) 1 -}}1{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Hard-fail when the git server is enabled but blob storage is misconfigured.
Downgraded to a non-fatal NOTES.txt warning when rr.gitServer.skipBlobStorageValidation
is true -- the escape hatch for providers we cannot inspect at template time (e.g.
RR_BLOB_STORAGE_PROVIDER / RR_DEFAULT_* injected via envFrom). No-op otherwise.
*/}}
{{- define "retool.gitServer.validateBlobStorage" -}}
{{- if and (eq (include "retool.gitServer.blobStorageMisconfigured" .) "1") (not .Values.rr.gitServer.skipBlobStorageValidation) -}}
{{- fail "rr git server is enabled but blob storage is misconfigured: set exactly one of rr.blobStorage.s3, rr.blobStorage.gcs, rr.blobStorage.azure, or supply RR_BLOB_STORAGE_PROVIDER / RR_DEFAULT_* via env / environmentVariables / environmentSecrets. If those vars are injected another way (e.g. envFrom), set rr.gitServer.skipBlobStorageValidation=true to downgrade this hard error to a warning." -}}
{{- end -}}
{{- end -}}

{{/*
Guard against the pre-rename RR values layout. The whole stack used to be named
"r2" (top-level `r2:` master switch), and its components used to be top-level
keys (jsExecutor, r2Agent, agentSandbox, rrGitServer, blobStorage); everything is
now named "rr" and nested under .Values.rr. A chart upgrade would otherwise
SILENTLY ignore any config still set under the old names — quietly disabling RR —
so fail loudly with the exact key moves instead.

Two classes of stale config are caught:
  1. Old TOP-LEVEL keys (the master switch and the un-nested components).
  2. Old component LEAF names nested under the new `rr:` block (e.g. someone
     who moved config under `rr:` but kept `r2Agent`/`rrAgent`/`rrGitServer`/
     `rrBlobStorage` instead of the renamed `agent`/`gitServer`/`blobStorage`).
*/}}
{{- define "retool.rr.validateLegacyValues" -}}
{{- $found := list -}}
{{/* 1. old top-level keys */}}
{{- $topMoves := list
  (list "r2"           "rr")
  (list "jsExecutor"   "rr.jsExecutor")
  (list "r2Agent"      "rr.agent")
  (list "agentSandbox" "rr.agentSandbox")
  (list "rrGitServer"  "rr.gitServer")
  (list "blobStorage"  "rr.blobStorage") -}}
{{- range $move := $topMoves -}}
{{- if hasKey $.Values (index $move 0) -}}
{{- $found = append $found (printf "  %s:  ->  %s:" (index $move 0) (index $move 1)) -}}
{{- end -}}
{{- end -}}
{{/* 2. old leaf names nested under rr: */}}
{{- $rr := $.Values.rr | default dict -}}
{{- $childMoves := list
  (list "r2Agent"       "rr.agent")
  (list "rrAgent"       "rr.agent")
  (list "rrGitServer"   "rr.gitServer")
  (list "rrBlobStorage" "rr.blobStorage") -}}
{{- range $move := $childMoves -}}
{{- if hasKey $rr (index $move 0) -}}
{{- $found = append $found (printf "  rr.%s:  ->  %s:" (index $move 0) (index $move 1)) -}}
{{- end -}}
{{- end -}}
{{- if $found -}}
{{- fail (printf "\n\nACTION REQUIRED: update your Helm values file.\n\nThe RR (formerly \"r2\") values layout changed: the master switch and every component it needs now live under the top-level `rr:` block. The keys below are still set in your values but are NO LONGER READ, which would silently disable RR. This deploy is blocked until you fix it.\n\nTo fix: edit your values file (values.yaml / your Helm values overrides) and rename / move these keys:\n\n%s\n\nThe master switch is now `rr.enabled`. See the chart's values.yaml for the full new layout." (join "\n" $found)) -}}
{{- end -}}
{{- end -}}

{{/*
Render the seccomp-install initContainer image reference.

The pinned digest lives here, not in values.yaml, so that overrides actually
take effect. Helm deep-merges values, so a default digest in values.yaml would
survive any user override of initImage.repository/tag and keep pulling the
original pinned image (a digest always wins over a tag in an image ref), or
fail outright against a mirror that lacks that digest. Instead we only append
the pinned digest when the repository and tag are still the chart defaults and
the user hasn't supplied their own digest.
Usage: (include "retool.initImage" .)
*/}}
{{- define "retool.initImage" -}}
{{- $i := .Values.initImage -}}
{{- $defaultRepository := "busybox" -}}
{{- $defaultTag := "1.37.0" -}}
{{- $defaultDigest := "sha256:b3255e7dfbcd10cb367af0d409747d511aeb66dfac98cf30e97e87e4207dd76f" -}}
{{- $repository := $i.repository -}}
{{- $tag := toString $i.tag -}}
{{- $digest := $i.digest | default "" -}}
{{- if and (not $digest) (eq $repository $defaultRepository) (eq $tag $defaultTag) -}}
{{- $digest = $defaultDigest -}}
{{- end -}}
{{- printf "%s:%s" $repository $tag -}}
{{- if $digest }}@{{ $digest }}{{ end -}}
{{- end -}}

{{/*
Set code executor image tag
Usage: (template "retool.codeExecutor.image.tag" .)
*/}}
{{- define "retool.codeExecutor.image.tag" -}}
{{- if .Values.codeExecutor.image.tag -}}
  {{- .Values.codeExecutor.image.tag -}}
{{- else if .Values.image.tag -}}
  {{- $valid_retool_version_regexp := "([0-9]+\\.[0-9]+(\\.[0-9]+)?(-[a-zA-Z0-9]+)?)" }}
  {{- $semver_version_regexp := "[0-9]+\\.[0-9]+(\\.[0-9]+)?" }}
  {{- $retool_version_with_ce := ( and ( regexMatch $valid_retool_version_regexp $.Values.image.tag ) ( semverCompare ">= 3.20.15-0" ( regexFind $semver_version_regexp $.Values.image.tag ) ) ) }}
  {{- if $retool_version_with_ce -}}
    {{- .Values.image.tag -}}
  {{- else -}}
    {{- "1.1.0" -}}
  {{- end -}}
{{- else -}}
  {{- fail "Please set a value for .Values.image.tag or .Values.codeExecutor.image.tag" }}
{{- end -}}
{{- end -}}

{{/*
Set JS executor image tag
Usage: (template "retool.jsExecutor.image.tag" .)
*/}}
{{- define "retool.jsExecutor.image.tag" -}}
{{- if .Values.rr.jsExecutor.image.tag -}}
  {{- .Values.rr.jsExecutor.image.tag -}}
{{- else if .Values.image.tag -}}
  {{- $valid_retool_version_regexp := "([0-9]+\\.[0-9]+(\\.[0-9]+)?(-[a-zA-Z0-9]+)?)" }}
  {{- $semver_version_regexp := "[0-9]+\\.[0-9]+(\\.[0-9]+)?" }}
  {{- $retool_version_with_ce := ( and ( regexMatch $valid_retool_version_regexp $.Values.image.tag ) ( semverCompare ">= 3.20.15-0" ( regexFind $semver_version_regexp $.Values.image.tag ) ) ) }}
  {{- if $retool_version_with_ce -}}
    {{- .Values.image.tag -}}
  {{- else -}}
    {{- "1.1.0" -}}
  {{- end -}}
{{- else -}}
  {{- fail "Please set a value for .Values.image.tag or .Values.rr.jsExecutor.image.tag" }}
{{- end -}}
{{- end -}}

{{- define "retool_version_with_java_dbconnector_opt_out" -}}
{{- $output := "" -}}
{{- $valid_retool_version_regexp := "([0-9]+\\.[0-9]+(\\.[0-9]+)?(-[a-zA-Z0-9]+)?)" }}
{{- $semver_version_regexp := "[0-9]+\\.[0-9]+(\\.[0-9]+)?" }}
{{- if not ( regexMatch $valid_retool_version_regexp .Values.image.tag ) -}}
  {{- $output = "1" -}}
{{- else if semverCompare ">= 3.93.0-0" ( regexFind $semver_version_regexp .Values.image.tag ) -}}
  {{- $output = "1" -}}
{{- else -}}
  {{- $output = "" -}}
{{- end -}}
{{- $output -}}
{{- end -}}

{{/*
Checks whether or not ExternalSecret definitions are enabled and can potentially clobber secrets or explicitly allow additional direct secret refs.
*/}}
{{- define "shouldIncludeConfigSecretsEnvVars" -}}
{{- $output := "" -}}
{{- if or (not (or (.Values.externalSecrets.enabled) (.Values.externalSecrets.externalSecretsOperator.enabled))) .Values.externalSecrets.includeConfigSecrets -}}
  {{- $output = "1" -}}
{{- else -}}
  {{- $output = "" -}}
{{- end -}}
{{- $output -}}
{{- end -}}

{{/*
Resolve whether the js-executor needs NET_ADMIN/NET_RAW and should install the
iptables rules that isolate sandbox network access.

  null (default): grant and install iptables below 4.58.0 (and for non-semver
                  tags); drop and disable iptables at 4.58.0+.
  true          : always grant NET_ADMIN/NET_RAW and install iptables.
  false         : always drop NET_ADMIN/NET_RAW and disable iptables.

Usage: (include "retool.jsExecutor.requireNetAdminAndInstallIptables" .)
*/}}
{{- define "retool.jsExecutor.requireNetAdminAndInstallIptables" -}}
{{- $flag := .Values.rr.jsExecutor.requireNetAdminAndInstallIptables -}}
{{- if kindIs "bool" $flag -}}
  {{- if $flag -}}1{{- end -}}
{{- else if kindIs "invalid" $flag -}}
  {{- $tag := include "retool.jsExecutor.image.tag" . -}}
  {{- $semver_version_regexp := "^[0-9]+\\.[0-9]+(\\.[0-9]+)?" -}}
  {{- if and (regexMatch $semver_version_regexp $tag) (semverCompare ">= 4.58.0-0" (regexFind $semver_version_regexp $tag)) -}}
  {{- else -}}
1
  {{- end -}}
{{- else -}}
  {{- fail (printf "rr.jsExecutor.requireNetAdminAndInstallIptables must be true, false, or null (got %s)" (kindOf $flag)) -}}
{{- end -}}
{{- end -}}

{{/*
Render the topologySpreadConstraints of one component.
"sources" lists the values blocks to read, most specific first (for example
the worker block, then its parent block, then .Values). The first block that
sets the topologySpreadConstraints key wins, so an explicit empty list
disables constraints for that component. Blocks without the key fall through.
A constraint that sets no labelSelector gets the component's selector labels,
so a single list (for example the global .Values.topologySpreadConstraints)
spreads each component on its own pods only.
Renders nothing when the resolved list is empty.
Usage:
  include "retool.topologySpreadConstraints" (dict "sources" (list .Values.workflows .Values) "selectorLabels" (include "retool.workflowBackend.selectorLabels" . | fromYaml))
*/}}
{{- define "retool.topologySpreadConstraints" -}}
{{- $constraints := list -}}
{{- $found := false -}}
{{- range $source := .sources -}}
{{- if and (not $found) (kindIs "map" $source) (hasKey $source "topologySpreadConstraints") -}}
{{- $constraints = $source.topologySpreadConstraints | default list -}}
{{- $found = true -}}
{{- end -}}
{{- end -}}
{{- $out := list -}}
{{- range $constraints -}}
{{- $c := deepCopy . -}}
{{- if not (hasKey $c "labelSelector") -}}
{{- $_ := set $c "labelSelector" (dict "matchLabels" $.selectorLabels) -}}
{{- end -}}
{{- $out = append $out $c -}}
{{- end -}}
{{- if $out -}}
{{- toYaml $out -}}
{{- end -}}
{{- end -}}
