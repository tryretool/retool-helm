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

    def test_non_numeric_node_port_is_rejected(self):
        self.assert_rejected("service.nodePort", "--set", "service.nodePort=auto")

    def test_negative_integer_service_port_is_rejected(self):
        self.assert_rejected("service.externalPort", "--set-json", "service.externalPort=-1")

    def test_service_lists_accept_lists(self):
        self.assert_accepted(
            "--set-json", 'service.externalIPs=["192.168.0.1"]',
            "--set-json", 'service.loadBalancerSourceRanges=["10.0.0.0/8"]',
        )

    def test_service_external_ips_rejects_a_string(self):
        self.assert_rejected("service.externalIPs", "--set", "service.externalIPs=192.168.0.1")

    def test_service_annotations_reject_a_list(self):
        self.assert_rejected("service.annotations", "--set-json", 'service.annotations=["a"]')

    def test_service_annotations_accept_null(self):
        self.assert_accepted("--set-json", "service.annotations=null")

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

    def test_ingress_hosts_rejects_a_string(self):
        self.assert_rejected("ingress.hosts", "--set", "ingress.hosts=retool.example.com")

    def test_ingress_tls_rejects_a_string(self):
        self.assert_rejected("ingress.tls", "--set", "ingress.tls=retool-tls")

    def test_ingress_path_type_accepts_null(self):
        self.assert_accepted("--set-json", "ingress.pathType=null")

    def test_ingress_path_type_rejects_a_number(self):
        self.assert_rejected("ingress.pathType", "--set-json", "ingress.pathType=1")

    def test_http_route_accepts_lists(self):
        self.assert_accepted(
            "--set", "httpRoute.enabled=true",
            "--set-json", 'httpRoute.parentRefs=[{"name":"my-gateway"}]',
            "--set-json", 'httpRoute.hostnames=["retool.example.com"]',
        )

    def test_http_route_hostnames_rejects_a_string(self):
        self.assert_rejected("httpRoute.hostnames", "--set", "httpRoute.hostnames=retool.example.com")

    def test_http_route_accepts_rules(self):
        self.assert_accepted(
            "--set", "httpRoute.enabled=true",
            "--set-json", 'httpRoute.parentRefs=[{"name":"my-gateway"}]',
            "--set-json", 'httpRoute.rules=[{"matches":[{"path":{"type":"PathPrefix","value":"/"}}]}]',
        )

    def test_http_route_rules_rejects_a_string(self):
        self.assert_rejected("httpRoute.rules", "--set", "httpRoute.rules=/")

    def test_http_route_parent_refs_rejects_a_string(self):
        self.assert_rejected("httpRoute.parentRefs", "--set", "httpRoute.parentRefs=my-gateway")

    def test_http_route_enabled_rejects_a_string(self):
        self.assert_rejected("httpRoute.enabled", "--set-string", "httpRoute.enabled=true")

    def test_service_account_automount_accepts_string_boolean(self):
        self.assert_accepted("--set-string", "serviceAccount.automountToken=true")

    def test_service_account_automount_rejects_other_strings(self):
        self.assert_rejected("serviceAccount.automountToken", "--set", "serviceAccount.automountToken=yes")

    def test_service_account_name_rejects_a_number(self):
        self.assert_rejected("serviceAccount.name", "--set-json", "serviceAccount.name=1")

    def test_service_account_create_rejects_a_string(self):
        self.assert_rejected("serviceAccount.create", "--set-string", "serviceAccount.create=false")

    def test_block_cloud_metadata_egress_accepts_bool(self):
        self.assert_accepted("--set", "networkPolicy.blockCloudMetadataEgress=true")

    def test_block_cloud_metadata_egress_rejects_a_string(self):
        # A string is not a bool, so the template would silently fall back to auto.
        self.assert_rejected(
            "networkPolicy.blockCloudMetadataEgress",
            "--set-string", "networkPolicy.blockCloudMetadataEgress=false",
        )

    def test_blocked_ranges_rejects_a_string(self):
        self.assert_rejected("networkPolicy.blockedRanges", "--set", "networkPolicy.blockedRanges=10.0.0.0/8")

    def test_security_group_policy_accepts_group_ids(self):
        self.assert_accepted(
            "--set", "securityGroupPolicy.enabled=true",
            "--set-json", 'securityGroupPolicy.groupIds=["sg-0123456789abcdef0"]',
        )

    def test_security_group_ids_rejects_a_string(self):
        self.assert_rejected("securityGroupPolicy.groupIds", "--set", "securityGroupPolicy.groupIds=sg-1")

    def test_cluster_domain_accepts_null(self):
        self.assert_accepted("--set-json", "clusterDomain=null")

    def test_cluster_domain_rejects_a_number(self):
        self.assert_rejected("clusterDomain", "--set-json", "clusterDomain=1")

    # Sections not yet annotated, and unknown keys

    def test_unknown_keys_are_accepted(self):
        # Flips once unknown keys are rejected (strict mode).
        self.assert_accepted("--set", "backend.notAKey=1", "--set", "notATopLevelKey=1")


if __name__ == "__main__":
    unittest.main()
