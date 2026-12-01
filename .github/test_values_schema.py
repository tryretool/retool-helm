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

    def test_name_overrides_accept_strings(self):
        self.assert_accepted("--set", "nameOverride=rt", "--set", "fullnameOverride=my-retool")

    def test_non_string_name_override_is_rejected(self):
        self.assert_rejected("nameOverride", "--set-json", "nameOverride=1")

    def test_non_string_fullname_override_is_rejected(self):
        self.assert_rejected("fullnameOverride", "--set-json", 'fullnameOverride={"a":1}')

    def test_license_key_accepts_null(self):
        self.assert_accepted(
            "--set-json", "config.licenseKey=null",
            "--set", "config.licenseKeySecretName=retool-license",
            "--set", "config.licenseKeySecretKey=key",
        )

    def test_non_string_license_key_is_rejected(self):
        self.assert_rejected("config.licenseKey", "--set-json", "config.licenseKey=123")

    def test_use_insecure_cookies_accepts_string_boolean(self):
        self.assert_accepted("--set-string", "config.useInsecureCookies=true")

    def test_use_insecure_cookies_rejects_other_strings(self):
        self.assert_rejected("config.useInsecureCookies", "--set", "config.useInsecureCookies=yes")

    def test_db_connector_timeout_accepts_numeric_string(self):
        self.assert_accepted("--set-string", "config.dbConnectorTimeout=60000")

    def test_db_connector_timeout_rejects_non_numeric_string(self):
        self.assert_rejected("config.dbConnectorTimeout", "--set", "config.dbConnectorTimeout=60s")

    def test_postgres_pool_max_size_accepts_null(self):
        self.assert_accepted("--set-json", "config.postgresPoolMaxSize=null")

    def test_empty_db_connector_timeout_and_pool_size_are_accepted(self):
        # Templates skip both when empty, so "" means "use Retool's default".
        self.assert_accepted(
            "--set", "config.dbConnectorTimeout=",
            "--set", "config.postgresPoolMaxSize=",
        )

    def test_negative_integer_pool_size_is_rejected(self):
        # `pattern` only checks strings; `minimum` covers integers.
        self.assert_rejected("config.postgresPoolMaxSize", "--set-json", "config.postgresPoolMaxSize=-1")

    def test_postgres_pool_max_size_rejects_non_numeric_string(self):
        self.assert_rejected("config.postgresPoolMaxSize", "--set", "config.postgresPoolMaxSize=ten")

    def test_google_auth_enabled_rejects_string(self):
        self.assert_rejected("config.auth.google.enabled", "--set-string", "config.auth.google.enabled=false")

    def test_google_client_secret_name_accepts_string(self):
        self.assert_accepted(
            "--set", "config.auth.google.clientId=id",
            "--set", "config.auth.google.clientSecretSecretName=google",
            "--set", "config.auth.google.clientSecretSecretKey=secret",
        )

    def test_non_string_encryption_key_is_rejected(self):
        self.assert_rejected("config.encryptionKey", "--set-json", "config.encryptionKey=123")

    def test_non_string_jwt_secret_name_is_rejected(self):
        self.assert_rejected("config.jwtSecretSecretName", "--set-json", 'config.jwtSecretSecretName=["a"]')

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

    def test_external_postgres_port_rejects_non_numeric_string(self):
        self.assert_rejected("config.postgresql.port", "--set", "config.postgresql.port=pg")

    def test_external_postgres_ssl_rejects_other_strings(self):
        self.assert_rejected("config.postgresql.ssl_enabled", "--set", "config.postgresql.ssl_enabled=yes")

    def test_non_string_external_postgres_host_is_rejected(self):
        self.assert_rejected("config.postgresql.host", "--set-json", 'config.postgresql.host=["a"]')

    def test_postgresql_enabled_rejects_string(self):
        self.assert_rejected("postgresql.enabled", "--set-string", "postgresql.enabled=false")

    def test_postgresql_ssl_enabled_accepts_string_boolean(self):
        self.assert_accepted("--set-string", "postgresql.ssl_enabled=false")

    def test_postgresql_ssl_enabled_rejects_other_strings(self):
        self.assert_rejected("postgresql.ssl_enabled", "--set", "postgresql.ssl_enabled=no")

    def test_postgresql_service_port_accepts_numeric_string(self):
        self.assert_accepted("--set-string", "postgresql.service.port=5432")

    def test_postgresql_service_port_rejects_non_numeric_string(self):
        self.assert_rejected("postgresql.service.port", "--set", "postgresql.service.port=pg")

    def test_non_string_postgresql_username_is_rejected(self):
        self.assert_rejected("postgresql.auth.username", "--set-json", "postgresql.auth.username=1")

    def test_postgresql_admin_password_and_name_override_accept_strings(self):
        self.assert_accepted(
            "--set", "postgresql.auth.postgresPassword=secret",
            "--set", "postgresql.nameOverride=db",
        )

    def test_postgresql_image_tag_accepts_number(self):
        self.assert_accepted("--set-json", "postgresql.image.tag=15")

    def test_postgresql_image_tag_rejects_list(self):
        self.assert_rejected("postgresql.image.tag", "--set-json", 'postgresql.image.tag=["15"]')

    def test_postgresql_persistence_enabled_rejects_string(self):
        self.assert_rejected(
            "postgresql.primary.persistence.enabled",
            "--set-string", "postgresql.primary.persistence.enabled=false",
        )

    def test_other_postgresql_subchart_keys_are_accepted(self):
        self.assert_accepted("--set", "postgresql.primary.persistence.size=20Gi")

    # Sections not yet annotated, and unknown keys

    def test_unknown_keys_are_accepted(self):
        # Flips once unknown keys are rejected (strict mode).
        self.assert_accepted("--set", "backend.notAKey=1", "--set", "notATopLevelKey=1")


if __name__ == "__main__":
    unittest.main()
