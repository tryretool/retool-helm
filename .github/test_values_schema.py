"""Check that values.schema.json accepts valid values and rejects invalid ones.

Test the choices the schema makes, not each key's plain type (generate.sh
already requires one on every key): a type wider than the default (numeric
strings, string booleans, ""), an enum or pattern, a switch that must reject
strings, and keys the chart handles itself. One case per rule per section is
enough. Setting a key to null tests nothing: Helm drops it before validating.
"""

import subprocess
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
BASE = [
    "helm", "template", "schema", "charts/retool",
    "--values", "charts/retool/ci/test-install-values.yaml",
]
# Helm 3 and Helm 4 word schema errors differently but share this preamble.
SCHEMA_ERROR = "values don't meet the specifications of the schema"


def render(*args):
    return subprocess.run(BASE + list(args), cwd=ROOT, text=True, capture_output=True)


def supports_skip_schema_validation():
    help_text = subprocess.run(
        ["helm", "template", "--help"], text=True, capture_output=True
    ).stdout
    return "--skip-schema-validation" in help_text


class ValuesSchemaTests(unittest.TestCase):
    def assert_accepted(self, *args):
        result = render(*args)
        self.assertEqual(result.returncode, 0, result.stderr)

    def assert_rejected(self, key, *args):
        """Assert that the schema, not a template, rejects `key`."""
        result = render(*args)
        self.assertNotEqual(result.returncode, 0, "rendered, but the schema should have rejected it")
        self.assertIn(SCHEMA_ERROR, result.stderr)
        # Helm 3 reports `image.tag`, Helm 4 reports `/image/tag`.
        pointer = "/" + key.replace(".", "/")
        self.assertTrue(
            key in result.stderr or pointer in result.stderr,
            f"expected an error about {key}, got:\n{result.stderr}",
        )

    # image

    def test_ci_values_are_accepted(self):
        self.assert_accepted()

    def test_empty_image_tag_is_rejected(self):
        self.assert_rejected("image.tag", "--set", "image.tag=")

    def test_unknown_pull_policy_is_rejected(self):
        self.assert_rejected("image.pullPolicy", "--set", "image.pullPolicy=Sometimes")

    def test_non_string_repository_is_rejected(self):
        self.assert_rejected("image.repository", "--set-json", "image.repository=123")

    def test_pull_secrets_accepts_a_list(self):
        self.assert_accepted("--set-json", 'image.pullSecrets=[{"name":"my-registry"}]')

    def test_pull_secrets_rejects_a_string(self):
        self.assert_rejected("image.pullSecrets", "--set", "image.pullSecrets=my-registry")

    @unittest.skipUnless(supports_skip_schema_validation(), "needs Helm 3.16+")
    def test_template_still_requires_image_tag_without_the_schema(self):
        result = render("--set", "image.tag=", "--skip-schema-validation")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("Please set a value for .Values.image.tag", result.stderr)

    # credentials-database (nameOverride, fullnameOverride, config, postgresql)

    def test_use_insecure_cookies_accepts_string_boolean(self):
        self.assert_accepted("--set-string", "config.useInsecureCookies=true")

    def test_use_insecure_cookies_rejects_other_strings(self):
        self.assert_rejected("config.useInsecureCookies", "--set", "config.useInsecureCookies=yes")

    def test_db_connector_timeout_accepts_numeric_string(self):
        self.assert_accepted("--set-string", "config.dbConnectorTimeout=60000")

    def test_db_connector_timeout_rejects_non_numeric_string(self):
        self.assert_rejected("config.dbConnectorTimeout", "--set", "config.dbConnectorTimeout=60s")

    def test_empty_db_connector_timeout_and_pool_size_are_accepted(self):
        # Templates skip both when empty, so "" means "use Retool's default".
        self.assert_accepted(
            "--set", "config.dbConnectorTimeout=",
            "--set", "config.postgresPoolMaxSize=",
        )

    def test_negative_integer_pool_size_is_rejected(self):
        # `pattern` only checks strings; `minimum` covers integers.
        self.assert_rejected("config.postgresPoolMaxSize", "--set-json", "config.postgresPoolMaxSize=-1")

    def test_google_auth_enabled_rejects_string(self):
        self.assert_rejected("config.auth.google.enabled", "--set-string", "config.auth.google.enabled=false")

    def test_external_postgres_accepts_string_port_and_ssl(self):
        self.assert_accepted(
            "--set", "postgresql.enabled=false",
            "--set", "config.postgresql.host=db.example.com",
            "--set-string", "config.postgresql.port=5432",
            "--set", "config.postgresql.db=retool",
            "--set", "config.postgresql.user=retool",
            "--set", "config.postgresql.passwordSecretName=pg",
            "--set-string", "config.postgresql.ssl_enabled=true",
        )

    def test_postgresql_enabled_rejects_string(self):
        self.assert_rejected("postgresql.enabled", "--set-string", "postgresql.enabled=false")

    def test_postgresql_image_tag_accepts_number(self):
        self.assert_accepted("--set-json", "postgresql.image.tag=15")

    # images-env

    def test_init_image_accepts_numeric_tag_and_null_digest(self):
        self.assert_accepted(
            "--set-json", "initImage.tag=1.37",
            "--set-json", "initImage.digest=null",
        )

    def test_empty_image_pull_policy_is_accepted(self):
        # Templates treat "" as unset (or Kubernetes fills in its default).
        self.assert_accepted(
            "--set", "image.pullPolicy=",
        )

    def test_env_accepts_scalar_and_value_from_entries(self):
        self.assert_accepted(
            "--set", "env.FOO=bar",
            "--set-json", 'env.POD_IP={"valueFrom":{"fieldRef":{"fieldPath":"status.podIP"}}}',
        )

    def test_env_as_list_is_rejected(self):
        self.assert_rejected("env", "--set-json", 'env=[{"name":"FOO","value":"bar"}]')

    def test_environment_variables_as_map_is_rejected(self):
        self.assert_rejected("environmentVariables", "--set-json", 'environmentVariables={"FOO":"bar"}')

    def test_external_secrets_enabled_string_is_rejected(self):
        self.assert_rejected("externalSecrets.enabled", "--set-string", "externalSecrets.enabled=false")

    def test_external_secrets_operator_accepts_zero_seconds_refresh_interval(self):
        self.assert_accepted(
            "--set", "externalSecrets.externalSecretsOperator.enabled=true",
            "--set", "externalSecrets.externalSecretsOperator.useLegacyCR=false",
            "--set", "externalSecrets.externalSecretsOperator.refreshInterval=0s",
            "--set", "externalSecrets.externalSecretsOperator.secretStoreRef.kind=ClusterSecretStore",
            "--set-json", 'externalSecrets.externalSecretsOperator.secretRef=[{"name":"retool-config","path":"global-retool-config"}]',
        )

    def test_unknown_secret_store_kind_is_rejected(self):
        self.assert_rejected(
            "externalSecrets.externalSecretsOperator.secretStoreRef.kind",
            "--set", "externalSecrets.externalSecretsOperator.secretStoreRef.kind=Store",
        )

    def test_external_secrets_operator_refresh_interval_without_unit_is_rejected(self):
        # Rendered unquoted, so `0` or "0" becomes an integer the ExternalSecret CRD rejects.
        self.assert_rejected(
            "externalSecrets.externalSecretsOperator.refreshInterval",
            "--set", "externalSecrets.externalSecretsOperator.refreshInterval=0",
        )
        self.assert_rejected(
            "externalSecrets.externalSecretsOperator.refreshInterval",
            "--set-string", "externalSecrets.externalSecretsOperator.refreshInterval=0",
        )

    def test_deployment_template_overrides_are_accepted(self):
        # Reserved for installers that wrap the chart; deliberately not in values.yaml.
        self.assert_accepted(
            "--set", "deploymentTemplateType=custom",
            "--set-json", "deploymentTemplateVersion=1.2",
        )

    # networking

    def test_service_type_accepts_kubernetes_types(self):
        self.assert_accepted("--set", "service.type=LoadBalancer")
        self.assert_accepted("--set", "service.type=NodePort", "--set", "service.nodePort=30080")

    def test_empty_service_type_is_accepted(self):
        # Templates treat "" as unset (or Kubernetes fills in its default).
        self.assert_accepted(
            "--set", "service.type=",
        )

    def test_unknown_service_type_is_rejected(self):
        self.assert_rejected("service.type", "--set", "service.type=Public")

    def test_service_ports_accept_numeric_strings(self):
        self.assert_accepted(
            "--set-string", "service.externalPort=8080",
            "--set-string", "service.internalPort=3000",
        )

    def test_non_numeric_service_port_is_rejected(self):
        self.assert_rejected("service.externalPort", "--set", "service.externalPort=http")
        self.assert_rejected("service.internalPort", "--set-string", "service.internalPort=")

    def test_node_port_accepts_numeric_string_and_empty(self):
        self.assert_accepted("--set-string", "service.nodePort=30080")
        self.assert_accepted("--set-string", "service.nodePort=")

    def test_negative_integer_service_port_is_rejected(self):
        self.assert_rejected("service.externalPort", "--set-json", "service.externalPort=-1")

    def test_ingress_enabled_rejects_a_string(self):
        self.assert_rejected("ingress.enabled", "--set-string", "ingress.enabled=false")

    def test_ingress_accepts_host_name_and_lists(self):
        self.assert_accepted(
            "--set", "ingress.hostName=retool.example.com",
            "--set", "ingress.ingressClassName=nginx",
            "--set-json", 'ingress.tls=[{"secretName":"retool-tls","hosts":["retool.example.com"]}]',
        )
        self.assert_accepted(
            "--set-json", 'ingress.hosts=[{"host":"retool.example.com","paths":[{"path":"/"}]}]',
        )

    def test_http_route_accepts_rules(self):
        self.assert_accepted(
            "--set", "httpRoute.enabled=true",
            "--set-json", 'httpRoute.parentRefs=[{"name":"my-gateway"}]',
            "--set-json", 'httpRoute.rules=[{"matches":[{"path":{"type":"PathPrefix","value":"/"}}]}]',
        )

    def test_service_account_automount_accepts_string_boolean(self):
        self.assert_accepted("--set-string", "serviceAccount.automountToken=true")

    def test_service_account_automount_rejects_other_strings(self):
        self.assert_rejected("serviceAccount.automountToken", "--set", "serviceAccount.automountToken=yes")

    def test_block_cloud_metadata_egress_rejects_a_string(self):
        # A string is not a bool, so the template would silently fall back to auto.
        self.assert_rejected(
            "networkPolicy.blockCloudMetadataEgress",
            "--set-string", "networkPolicy.blockCloudMetadataEgress=false",
        )

    # pod settings

    def test_probe_numbers_accept_numeric_strings(self):
        self.assert_accepted(
            "--set-string", "livenessProbe.initialDelaySeconds=45",
            "--set-string", "readinessProbe.successThreshold=2",
            "--set-string", "startupProbe.failureThreshold=60",
        )

    def test_probe_numbers_reject_non_numeric_strings(self):
        self.assert_rejected("livenessProbe.timeoutSeconds", "--set", "livenessProbe.timeoutSeconds=10s")
        self.assert_rejected("readinessProbe.periodSeconds", "--set-string", "readinessProbe.periodSeconds=-1")
        self.assert_rejected("startupProbe.failureThreshold", "--set-json", "startupProbe.failureThreshold=1.5")

    def test_empty_probe_scheme_is_accepted(self):
        # Templates omit an empty scheme, so Kubernetes uses HTTP.
        self.assert_accepted(
            "--set", "livenessProbe.scheme=",
            "--set", "readinessProbe.scheme=",
            "--set", "startupProbe.scheme=",
        )

    def test_negative_integer_probe_number_is_rejected(self):
        self.assert_rejected("livenessProbe.periodSeconds", "--set-json", "livenessProbe.periodSeconds=-1")

    def test_probe_scheme_rejects_unknown_scheme(self):
        self.assert_rejected("livenessProbe.scheme", "--set", "livenessProbe.scheme=TCP")
        self.assert_rejected("startupProbe.scheme", "--set", "startupProbe.scheme=http")

    def test_probe_enabled_rejects_a_string(self):
        self.assert_rejected("readinessProbe.enabled", "--set-string", "readinessProbe.enabled=false")
        self.assert_rejected("preStopHook.enabled", "--set-string", "preStopHook.enabled=false")

    def test_extra_containers_accepts_a_yaml_string(self):
        self.assert_accepted("--set-string", "extraContainers=- name: sidecar\n  image: busybox")

    def test_extra_containers_rejects_a_list(self):
        # The templates pass it to `tpl`, which fails on a list.
        self.assert_rejected("extraContainers", "--set-json", 'extraContainers=[{"name":"sidecar","image":"busybox"}]')

    def test_extra_volumes_accept_lists(self):
        self.assert_accepted(
            "--set-json", 'extraVolumes=[{"name":"scratch","emptyDir":{}}]',
            "--set-json", 'extraVolumeMounts=[{"name":"scratch","mountPath":"/scratch"}]',
        )
        # No accepted case for a non-empty extraConfigMapMounts: the backend template
        # renders its mounts outside the container's volumeMounts, so it can't render.

    def test_extra_volumes_reject_non_empty_maps_and_strings(self):
        self.assert_rejected("extraVolumes", "--set-json", 'extraVolumes={"name":"scratch"}')
        self.assert_rejected("extraVolumeMounts", "--set", "extraVolumeMounts=scratch")
        self.assert_rejected("extraConfigMapMounts", "--set", "extraConfigMapMounts=my-ca")

    def test_resources_accepts_quantities(self):
        self.assert_accepted("--set-string", "resources.limits.cpu=2", "--set-json", "resources.requests.cpu=1")

    def test_resources_rejects_non_quantity(self):
        self.assert_rejected("resources.limits.cpu", "--set-json", 'resources.limits.cpu={"a":1}')

    def test_scheduling_keys_accept_kubernetes_structures(self):
        self.assert_accepted(
            "--set-json", 'tolerations=[{"key":"dedicated","operator":"Exists","effect":"NoSchedule"}]',
            "--set-json", 'nodeSelector={"pool":"retool"}',
            "--set-json", 'affinity={}',
            "--set-json", 'topologySpreadConstraints=[{"maxSkew":1,"topologyKey":"kubernetes.io/hostname","whenUnsatisfiable":"ScheduleAnyway"}]',
            "--set-json", 'podAnnotations={"a":"b"}',
            "--set-json", 'podLabels={"team":"x"}',
        )

    def test_scheduling_keys_reject_wrong_shapes(self):
        self.assert_rejected("tolerations", "--set-json", 'tolerations={"key":"dedicated"}')
        self.assert_rejected("nodeSelector", "--set-json", 'nodeSelector=["pool"]')
        self.assert_rejected("affinity", "--set", "affinity=none")
        self.assert_rejected("topologySpreadConstraints", "--set-json", 'topologySpreadConstraints={"maxSkew":1}')
        self.assert_rejected("podAnnotations", "--set-json", 'podAnnotations=["a"]')
        self.assert_rejected("podLabels", "--set", "podLabels=x")

    def test_existing_claim_accepts_legacy_false(self):
        self.assert_accepted("--set", "persistentVolumeClaim.existingClaim=false")

    def test_pod_disruption_budget_accepts_a_spec(self):
        self.assert_accepted("--set-string", "podDisruptionBudget.maxUnavailable=50%")

    def test_persistent_volume_claim_accepts_values(self):
        self.assert_accepted(
            "--set", "persistentVolumeClaim.enabled=true",
            "--set-json", "persistentVolumeClaim.size=10",
            "--set", "persistentVolumeClaim.storageClass=-",
        )

    def test_security_context_accepts_numeric_strings(self):
        self.assert_accepted(
            "--set", "securityContext.enabled=true",
            "--set-string", "securityContext.runAsUser=1001",
            "--set-json", 'securityContext.extraSecurityContext={"runAsNonRoot":true}',
        )

    def test_init_containers_accept_a_map_or_a_list(self):
        self.assert_accepted("--set-json", 'initContainers={"wait":{"image":"busybox"}}')
        self.assert_accepted("--set-json", 'initContainers=[{"image":"busybox"}]')

    def test_host_aliases_accepts_a_list_and_the_old_empty_map(self):
        self.assert_accepted("--set-json", 'hostAliases=[{"ip":"1.1.1.1","hostnames":["test.com"]}]')
        self.assert_accepted("--set-json", "hostAliases={}")

    def test_host_aliases_rejects_a_non_empty_map(self):
        self.assert_rejected("hostAliases", "--set-json", 'hostAliases={"ip":"1.1.1.1"}')

    # core services: replicaCount, jobRunner, backend, ui, dbconnector, multiplayer

    def test_replica_count_accepts_a_numeric_string(self):
        self.assert_accepted("--set-string", "replicaCount=3")

    def test_negative_integer_counts_are_rejected(self):
        # `pattern` only checks strings; `minimum` covers integers.
        self.assert_rejected("replicaCount", "--set-json", "replicaCount=-1")
        self.assert_rejected("dbconnector.replicas", "--set-json", "dbconnector.replicas=-1")
        self.assert_rejected("multiplayer.replicaCount", "--set-json", "multiplayer.replicaCount=-1")

    def test_non_numeric_replica_count_is_rejected(self):
        self.assert_rejected("replicaCount", "--set", "replicaCount=two")

    def test_job_runner_enabled_rejects_a_string(self):
        self.assert_rejected("jobRunner.enabled", "--set-string", "jobRunner.enabled=true")

    def test_dbconnector_replicas_reject_a_fraction(self):
        self.assert_rejected("dbconnector.replicas", "--set-json", "dbconnector.replicas=1.5")

    def test_multiplayer_environment_variables_accept_a_map(self):
        self.assert_accepted(
            "--set", "multiplayer.enabled=true",
            "--set", "multiplayer.environmentVariables.WEBSOCKET_ALLOWED_ORIGIN=retool.example.com",
        )

    def test_multiplayer_environment_variables_reject_a_list(self):
        self.assert_rejected(
            "multiplayer.environmentVariables",
            "--set-json", 'multiplayer.environmentVariables=[{"name":"A","value":"b"}]',
        )

    def test_multiplayer_ingress_paths_accept_a_path_type(self):
        self.assert_accepted(
            "--set", "multiplayer.enabled=true",
            "--set-json", 'multiplayer.ingress.paths=[{"path":"/api/multiplayer","port":"80","pathType":"Prefix"}]',
        )

    def test_multiplayer_service_internal_port_accepts_a_name(self):
        self.assert_accepted(
            "--set", "multiplayer.enabled=true", "--set", "multiplayer.service.internalPort=http-server"
        )

    def test_multiplayer_service_external_port_rejects_a_name(self):
        self.assert_rejected("multiplayer.service.externalPort", "--set", "multiplayer.service.externalPort=http")

    # workflows, codeExecutor, temporal, retool-temporal-services-helm

    def test_workflows_enabled_accepts_string_booleans_and_null(self):
        self.assert_accepted("--set-string", "workflows.enabled=true")
        self.assert_accepted("--set-string", "workflows.enabled=false")
        self.assert_accepted("--set", "workflows.enabled=null")

    def test_workflows_enabled_rejects_other_strings(self):
        self.assert_rejected("workflows.enabled", "--set", "workflows.enabled=yes")

    def test_workflows_counts_accept_numeric_strings(self):
        self.assert_accepted(
            "--set-string", "workflows.worker.replicaCount=3",
            "--set-string", "workflows.backend.replicaCount=2",
            "--set-string", "workflows.worker.postgresPoolMaxSize=50",
            "--set-string", "workflows.backend.postgresPoolMaxSize=50",
        )

    def test_empty_workflows_db_connector_timeout_is_accepted(self):
        # Templates treat "" as unset (or Kubernetes fills in its default).
        self.assert_accepted(
            "--set", "workflows.dbConnectorTimeout=",
        )

    def test_workflows_worker_replica_count_rejects_non_numeric(self):
        self.assert_rejected("workflows.worker.replicaCount", "--set", "workflows.worker.replicaCount=two")

    def test_workflows_negative_integer_replica_count_is_rejected(self):
        self.assert_rejected("workflows.worker.replicaCount", "--set-json", "workflows.worker.replicaCount=-1")

    def test_workflows_empty_startup_probe_scheme_is_accepted(self):
        self.assert_accepted("--set", "workflows.backend.startupProbe.scheme=")

    def test_workflows_startup_probe_enabled_rejects_a_string(self):
        # Tested with `if`, so the string "false" would turn the probe on.
        self.assert_rejected(
            "workflows.worker.startupProbe.enabled",
            "--set-string", "workflows.worker.startupProbe.enabled=false",
        )

    def test_workflows_config(self):
        self.assert_accepted(
            "--set", "workflows.config.nodeOptions=--max_old_space_size=2048",
            "--set", "workflows.config.otelCollector.enabled=true",
            "--set", "workflows.config.otelCollector.endpoint=http://collector:4317",
            "--set-json", 'workflows.config.environmentVariables=[{"name":"A","value":"1"}]',
        )
        self.assert_rejected(
            "workflows.config.environmentVariables",
            "--set-json", 'workflows.config.environmentVariables={"A":"1"}',
        )
        self.assert_rejected(
            "workflows.config.otelCollector.enabled",
            "--set-string", "workflows.config.otelCollector.enabled=true",
        )

    def test_code_executor_enabled_leaves_other_values_to_the_template(self):
        # The template rejects non-boolean values with a clearer message.
        result = render("--set", "codeExecutor.enabled=yes")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertNotIn(SCHEMA_ERROR, result.stderr)
        self.assertIn("codeExecutor.enabled must be true, false, or unset/null", result.stderr)

    def test_code_executor_volumes(self):
        self.assert_accepted(
            "--set-json", 'codeExecutor.volumes=[{"name":"v","emptyDir":{}}]',
            "--set-json", 'codeExecutor.volumeMounts=[{"name":"v","mountPath":"/v"}]',
        )
        # The old `{}` default stays valid.
        self.assert_accepted(
            "--set-json", "codeExecutor.volumes={}", "--set-json", "codeExecutor.volumeMounts={}"
        )
        self.assert_rejected(
            "codeExecutor.volumes", "--set-json", 'codeExecutor.volumes={"v":{"emptyDir":{}}}'
        )
        self.assert_rejected(
            "codeExecutor.volumeMounts", "--set-json", 'codeExecutor.volumeMounts={"v":{"mountPath":"/v"}}'
        )

    def test_code_executor_apparmor_installer(self):
        self.assert_accepted(
            "--set", "codeExecutor.appArmorProfileInstaller=cos",
            "--set", "codeExecutor.appArmorInstallerImage=registry.example.com/busybox:1.37",
            "--set-json", 'codeExecutor.appArmorInstaller.tolerations=[{"operator":"Exists"}]',
        )
        self.assert_accepted("--set", "codeExecutor.appArmorProfileInstaller=true")
        self.assert_rejected(
            "codeExecutor.appArmorProfileInstaller", "--set", "codeExecutor.appArmorProfileInstaller=1"
        )
        self.assert_rejected(
            "codeExecutor.appArmorInstaller.tolerations",
            "--set-json", 'codeExecutor.appArmorInstaller.tolerations={"operator":"Exists"}',
        )
        self.assert_rejected(
            "codeExecutor.appArmorInstaller.resources",
            "--set", "codeExecutor.appArmorInstaller.resources=small",
        )

    def test_temporal_enabled_rejects_a_string(self):
        # Tested with `if`, so the string "false" would turn it on.
        self.assert_rejected("temporal.enabled", "--set-string", "temporal.enabled=false")

    def test_temporal_subchart_enabled_rejects_a_string(self):
        self.assert_rejected(
            "retool-temporal-services-helm.enabled",
            "--set-string", "retool-temporal-services-helm.enabled=false",
        )

    # mcp

    def test_mcp_negative_integers_are_rejected(self):
        self.assert_rejected("mcp.replicaCount", "--set-json", "mcp.replicaCount=-1")
        self.assert_rejected(
            "mcp.ingress.paths",
            "--set-json", 'mcp.ingress.paths=[{"path":"/mcp","port":-1}]',
        )

    def test_empty_mcp_settings_is_accepted(self):
        # Templates treat "" as unset (or Kubernetes fills in its default).
        self.assert_accepted(
            "--set", "mcp.service.externalPort=",
            "--set", "mcp.service.internalPort=",
            "--set", "mcp.startupProbe.failureThreshold=",
            "--set", "mcp.test.imagePullPolicy=",
            "--set-json", 'mcp.ingress.paths=[{"path":"/mcp","pathType":""}]',
            "--set-json", 'mcp.httpRoute.rules=[{"path":"/mcp","pathType":""}]',
        )

    def test_mcp_enabled_rejects_a_string(self):
        # Tested with `if`, so the string "false" would deploy MCP.
        self.assert_rejected("mcp.enabled", "--set-string", "mcp.enabled=false")

    def test_mcp_test_hook_settings(self):
        self.assert_accepted("--set-json", "mcp.test.publicUrl=null")
        self.assert_rejected("mcp.test.imagePullPolicy", "--set", "mcp.test.imagePullPolicy=Sometimes")
        self.assert_rejected("mcp.test.image", "--set-json", "mcp.test.image=123")

    def test_mcp_replica_count_accepts_a_numeric_string(self):
        self.assert_accepted("--set-string", "mcp.replicaCount=2")
        self.assert_rejected("mcp.replicaCount", "--set", "mcp.replicaCount=two")

    def test_mcp_environment_variables_must_be_a_list(self):
        self.assert_accepted("--set-json", 'mcp.environmentVariables=[{"name":"FOO","value":"bar"}]')
        self.assert_rejected("mcp.environmentVariables", "--set", "mcp.environmentVariables=FOO")

    def test_mcp_route_flags_are_left_to_the_template(self):
        # The template rejects anything but true, false or null with migration guidance.
        self.assert_accepted("--set", "mcp.ingress.enabled=false", "--set", "mcp.httpRoute.enabled=false")
        self.assert_accepted("--set-json", "mcp.ingress.enabled=null")

    def test_mcp_ingress_paths(self):
        self.assert_accepted("--set-json", 'mcp.ingress.paths=[{"path":"/mcp","pathType":"Prefix","port":"4010"}]')
        self.assert_rejected("mcp.ingress.paths", "--set", "mcp.ingress.paths=/mcp")
        self.assert_rejected("mcp.ingress.paths.0.pathType", "--set-json", 'mcp.ingress.paths=[{"path":"/mcp","pathType":"PathPrefix"}]')
        self.assert_rejected("mcp.ingress.paths.0.port", "--set-json", 'mcp.ingress.paths=[{"path":"/mcp","port":"http"}]')

    def test_mcp_http_route_rules(self):
        self.assert_accepted("--set-json", 'mcp.httpRoute.rules=[{"path":"/mcp","pathType":"PathPrefix","port":4010}]')
        self.assert_rejected("mcp.httpRoute.rules.0.pathType", "--set-json", 'mcp.httpRoute.rules=[{"path":"/mcp","pathType":"Prefix"}]')
        self.assert_rejected("mcp.httpRoute.rules.0.path", "--set-json", 'mcp.httpRoute.rules=[{"path":1}]')

    # rr (master switch, jsExecutor, agent, gitServer, blobStorage)

    def test_rr_enabled_accepts_string_booleans(self):
        self.assert_accepted(
            "--set-string", "rr.enabled=false",
            "--set-string", "rr.jsExecutor.enabled=false",
        )

    def test_rr_negative_integer_replica_count_is_rejected(self):
        self.assert_rejected("rr.jsExecutor.replicaCount", "--set-json", "rr.jsExecutor.replicaCount=-1")

    def test_empty_git_server_repack_threshold_is_accepted(self):
        # Templates treat "" as unset (or Kubernetes fills in its default).
        self.assert_accepted(
            "--set", "rr.gitServer.repackThreshold=",
        )

    def test_rr_enabled_rejects_other_strings(self):
        self.assert_rejected("rr.enabled", "--set-string", "rr.enabled=yes")

    def test_rr_component_enabled_accepts_string_boolean_and_null(self):
        self.assert_accepted(
            "--set-string", "rr.jsExecutor.enabled=true",
            "--set", "rr.agent.enabled=null",
        )

    def test_rr_js_executor_enabled_rejects_other_strings(self):
        self.assert_rejected("rr.jsExecutor.enabled", "--set-string", "rr.jsExecutor.enabled=yes")

    def test_rr_non_mapping_component_is_left_to_the_template(self):
        # The template's error explains how to toggle the component; the
        # schema must not preempt it with a bare type error.
        result = render("--set", "rr.jsExecutor=true")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertNotIn(SCHEMA_ERROR, result.stderr)
        self.assertIn("rr.jsExecutor must be a mapping", result.stderr)

    def test_rr_js_executor_image_tag_accepts_a_number(self):
        self.assert_accepted(
            "--set", "rr.jsExecutor.enabled=true",
            "--set-json", "rr.jsExecutor.image.tag=4.58",
        )

    def test_rr_js_executor_pull_policy_accepts_empty(self):
        self.assert_accepted(
            "--set", "rr.jsExecutor.enabled=true",
            "--set-string", "rr.jsExecutor.image.pullPolicy=",
        )

    def test_rr_js_executor_pull_policy_rejects_unknown(self):
        self.assert_rejected("rr.jsExecutor.image.pullPolicy", "--set", "rr.jsExecutor.image.pullPolicy=Sometimes")

    def test_rr_js_executor_require_net_admin_rejects_a_string(self):
        self.assert_rejected(
            "rr.jsExecutor.requireNetAdminAndInstallIptables",
            "--set-string", "rr.jsExecutor.requireNetAdminAndInstallIptables=true",
        )

    def test_rr_js_executor_numbers_accept_numeric_strings(self):
        self.assert_accepted(
            "--set", "rr.jsExecutor.enabled=true",
            "--set-string", "rr.jsExecutor.replicaCount=2",
            "--set-string", "rr.jsExecutor.terminationGracePeriodSeconds=120",
            "--set-string", "rr.jsExecutor.startupProbe.failureThreshold=10",
        )

    def test_rr_js_executor_replica_count_rejects_non_numeric(self):
        self.assert_rejected("rr.jsExecutor.replicaCount", "--set", "rr.jsExecutor.replicaCount=two")

    def test_rr_js_executor_volumes_accept_a_list(self):
        self.assert_accepted(
            "--set", "rr.jsExecutor.enabled=true",
            "--set-json", 'rr.jsExecutor.volumes=[{"name":"scratch","emptyDir":{}}]',
            "--set-json", 'rr.jsExecutor.volumeMounts=[{"name":"scratch","mountPath":"/scratch"}]',
        )

    def test_rr_js_executor_volumes_reject_a_non_empty_map(self):
        self.assert_rejected(
            "rr.jsExecutor.volumes",
            "--set-json", 'rr.jsExecutor.volumes={"scratch":{"emptyDir":{}}}',
        )

    # rr.agentSandbox and rr.appServingLayer

    def test_agent_sandbox_enabled_accepts_string_booleans(self):
        self.assert_accepted("--set-string", "rr.agentSandbox.enabled=false")
        self.assert_accepted(
            "--set-string", "rr.agentSandbox.enabled=true",
            "--set", "rr.agentSandbox.externalSecret.name=agent-sandbox-secrets",
        )

    def test_rr_part_2_negative_integers_are_rejected(self):
        self.assert_rejected("rr.appServingLayer.port", "--set-json", "rr.appServingLayer.port=-1")

    def test_empty_agent_sandbox_settings_is_accepted(self):
        # Templates treat "" as unset (or Kubernetes fills in its default).
        self.assert_accepted(
            "--set", "rr.agentSandbox.networkPolicy.postgresPort=",
            "--set", "rr.agentSandbox.image.pullPolicy=",
            "--set", "rr.agentSandbox.proxy.service.type=",
        )

    def test_agent_sandbox_enabled_rejects_other_strings(self):
        self.assert_rejected("rr.agentSandbox.enabled", "--set", "rr.agentSandbox.enabled=yes")

    def test_agent_sandbox_init_image_tag_accepts_a_number(self):
        self.assert_accepted("--set-json", "rr.agentSandbox.initImage.tag=1.37")

    def test_agent_sandbox_host_network_rejects_a_string(self):
        self.assert_rejected("rr.agentSandbox.hostNetwork", "--set-string", "rr.agentSandbox.hostNetwork=false")

    def test_agent_sandbox_postgres_port_accepts_a_numeric_string(self):
        self.assert_accepted("--set-string", "rr.agentSandbox.postgres.port=5433")

    def test_agent_sandbox_postgres_port_rejects_a_non_numeric_string(self):
        self.assert_rejected("rr.agentSandbox.postgres.port", "--set", "rr.agentSandbox.postgres.port=postgres")

    def test_agent_sandbox_size_limit_accepts_a_number(self):
        self.assert_accepted("--set-json", "rr.agentSandbox.sandbox.tmpDirSizeLimit=21474836480")

    def test_agent_sandbox_proxy_timeout_accepts_empty_and_integer(self):
        self.assert_accepted("--set-string", "rr.agentSandbox.proxy.sandboxProxyTimeoutMs=")
        self.assert_accepted("--set-json", "rr.agentSandbox.proxy.sandboxProxyTimeoutMs=60000")

    def test_agent_sandbox_npm_auth_mode_rejects_unknown_modes(self):
        self.assert_rejected(
            "rr.agentSandbox.proxy.npmRegistry.authMode", "--set", "rr.agentSandbox.proxy.npmRegistry.authMode=basic"
        )

    def test_agent_sandbox_proxy_ingress_network_policy_accepts_a_pod_selector(self):
        self.assert_accepted(
            "--set-json", 'rr.agentSandbox.proxy.ingress.networkPolicy={"podSelector":{"app":"ingress-nginx"}}'
        )

    def test_agent_sandbox_wildcard_sandboxes_accepts_a_string_boolean(self):
        self.assert_accepted("--set-string", "rr.agentSandbox.wildcardSandboxes=false")

    def test_app_serving_layer_enabled_accepts_a_string_boolean(self):
        self.assert_accepted("--set-string", "rr.appServingLayer.enabled=false")

    def test_app_serving_layer_enabled_rejects_other_strings(self):
        self.assert_rejected("rr.appServingLayer.enabled", "--set", "rr.appServingLayer.enabled=yes")

    def test_non_map_components_reach_the_template_check(self):
        # The schema leaves these untyped so the template's clearer error is shown.
        for key in ("agentSandbox", "appServingLayer"):
            result = render("--set-json", f"rr.{key}=true")
            self.assertNotEqual(result.returncode, 0, result.stdout)
            self.assertNotIn(SCHEMA_ERROR, result.stderr)
            self.assertIn(f"rr.{key} must be a mapping", result.stderr)

    # agents and retoolos

    def test_agents_enabled_accepts_a_string_boolean(self):
        self.assert_accepted("--set-string", "agents.enabled=true")

    def test_agents_enabled_rejects_other_strings(self):
        self.assert_rejected("agents.enabled", "--set-string", "agents.enabled=yes")

    def test_retoolos_enabled_accepts_a_string_boolean(self):
        self.assert_accepted("--set-string", "retoolos.enabled=false")

    def test_retoolos_enabled_rejects_other_strings(self):
        self.assert_rejected("retoolos.enabled", "--set-string", "retoolos.enabled=on")

    def test_agent_worker_replica_count_accepts_a_numeric_string(self):
        self.assert_accepted("--set-string", "agents.worker.replicaCount=2")

    def test_agent_worker_replica_count_rejects_a_non_numeric_string(self):
        self.assert_rejected(
            "agents.worker.replicaCount", "--set-string", "agents.worker.replicaCount=two"
        )

    def test_agent_eval_worker_replica_count_rejects_a_float(self):
        self.assert_rejected(
            "agents.evalWorker.replicaCount", "--set-json", "agents.evalWorker.replicaCount=1.5"
        )

    def test_retoolos_worker_replica_count_rejects_a_negative_number(self):
        self.assert_rejected(
            "retoolos.worker.replicaCount", "--set-string", "retoolos.worker.replicaCount=-1"
        )
        # `pattern` only checks strings; `minimum` covers integers.
        for key in ("agents.worker.replicaCount", "agents.evalWorker.replicaCount", "retoolos.worker.replicaCount"):
            self.assert_rejected(key, "--set-json", f"{key}=-1")

    def test_agents_db_connector_timeout_accepts_a_number_and_a_numeric_string(self):
        self.assert_accepted(
            "--set", "agents.dbConnectorTimeout=120000",
            "--set-string", "retoolos.dbConnectorTimeout=120000",
        )

    def test_agents_db_connector_timeout_rejects_a_duration(self):
        self.assert_rejected(
            "agents.dbConnectorTimeout", "--set-string", "agents.dbConnectorTimeout=2m"
        )

    def test_worker_postgres_pool_max_size_rejects_a_non_numeric_string(self):
        self.assert_rejected(
            "retoolos.worker.postgresPoolMaxSize",
            "--set-string", "retoolos.worker.postgresPoolMaxSize=many",
        )

    def test_worker_postgres_pool_max_size_accepts_a_numeric_string(self):
        self.assert_accepted("--set-string", "agents.evalWorker.postgresPoolMaxSize=20")

    def test_agent_labels_reject_a_list(self):
        self.assert_rejected("agents.labels", "--set-json", 'agents.labels=["a"]')

    def test_retoolos_worker_annotations_reject_a_string(self):
        self.assert_rejected(
            "retoolos.worker.annotations", "--set", "retoolos.worker.annotations=foo"
        )

    def test_agents_affinity_accepts_an_object(self):
        self.assert_accepted(
            "--set-json",
            'agents.affinity={"nodeAffinity":{}}',
            "--set-json",
            'retoolos.worker.affinity={"podAntiAffinity":{}}',
        )

    def test_agent_worker_affinity_rejects_a_list(self):
        self.assert_rejected(
            "agents.worker.affinity", "--set-json", 'agents.worker.affinity=[{"a":1}]'
        )

    def test_worker_config_rejects_a_string(self):
        self.assert_rejected("agents.config", "--set", "agents.config=foo")

    def test_worker_node_options_rejects_a_number(self):
        self.assert_rejected(
            "retoolos.config.nodeOptions", "--set-json", "retoolos.config.nodeOptions=2048"
        )

    def test_worker_otel_collector_accepts_settings(self):
        self.assert_accepted(
            "--set", "agents.config.otelCollector.enabled=true",
            "--set", "agents.config.otelCollector.endpoint=http://collector:4317",
        )

    def test_worker_otel_collector_enabled_rejects_a_string(self):
        self.assert_rejected(
            "retoolos.config.otelCollector.enabled",
            "--set-string", "retoolos.config.otelCollector.enabled=true",
        )

    def test_worker_environment_variables_accept_a_list(self):
        self.assert_accepted(
            "--set-json", 'agents.config.environmentVariables=[{"name":"A","value":"b"}]'
        )

    def test_worker_environment_variables_reject_a_map(self):
        self.assert_rejected(
            "agents.config.environmentVariables",
            "--set-json", 'agents.config.environmentVariables={"A":"b"}',
        )

    def test_worker_startup_probe_enabled_rejects_a_string(self):
        self.assert_rejected(
            "agents.worker.startupProbe.enabled",
            "--set-string", "agents.worker.startupProbe.enabled=false",
        )

    def test_worker_startup_probe_accepts_numeric_strings_and_host(self):
        self.assert_accepted(
            "--set-string", "retoolos.worker.startupProbe.failureThreshold=60",
            "--set", "retoolos.worker.startupProbe.host=127.0.0.1",
            "--set", "retoolos.worker.startupProbe.scheme=HTTPS",
        )

    def test_worker_startup_probe_rejects_an_unknown_scheme(self):
        self.assert_rejected(
            "agents.evalWorker.startupProbe.scheme",
            "--set", "agents.evalWorker.startupProbe.scheme=TCP",
        )

    def test_worker_startup_probe_period_rejects_a_non_numeric_string(self):
        self.assert_rejected(
            "agents.evalWorker.startupProbe.periodSeconds",
            "--set-string", "agents.evalWorker.startupProbe.periodSeconds=10s",
        )

    def test_worker_resources_reject_a_bad_quantity(self):
        self.assert_rejected(
            "retoolos.worker.resources", "--set-json", "retoolos.worker.resources.limits.cpu=true"
        )

    def test_retoolos_slack_mode_accepts_http(self):
        self.assert_accepted("--set", "retoolos.slack.mode=http")

    def test_retoolos_slack_mode_rejects_an_unknown_mode(self):
        self.assert_rejected("retoolos.slack.mode", "--set", "retoolos.slack.mode=webhook")

    def test_retoolos_slack_secret_name_accepts_a_name(self):
        self.assert_accepted("--set", "retoolos.slack.secretName=retoolos-slack")

    def test_retoolos_slack_secret_name_rejects_a_map(self):
        self.assert_rejected(
            "retoolos.slack.secretName", "--set-json", 'retoolos.slack.secretName={"name":"x"}'
        )

    # Sections not yet annotated, and unknown keys

    def test_unknown_keys_are_accepted(self):
        # Flips once unknown keys are rejected (strict mode).
        self.assert_accepted("--set", "backend.notAKey=1", "--set", "notATopLevelKey=1")


if __name__ == "__main__":
    unittest.main()
