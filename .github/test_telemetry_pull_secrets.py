"""The telemetry pod must carry image.pullSecrets like every other Retool pod."""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml


ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True

SOURCE = "# Source: retool/templates/deployment_telemetry.yaml"
PULL_SECRETS = [{"name": "registry-a"}, {"name": "registry-b"}]


def render(extra):
    command = [
        "helm", "template", "retool", "charts/retool",
        "--values", "charts/retool/ci/test-install-values.yaml",
    ]
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "extra.yaml"
        path.write_text(yaml.safe_dump(extra))
        command.extend(("--values", str(path)))
        return subprocess.check_output(command, cwd=ROOT, text=True)


def telemetry_deployment(values):
    """Return the telemetry Deployment's raw text and its parsed pod spec."""
    values = {**values, "telemetry": {"enabled": True, **values.get("telemetry", {})}}
    for document in render(values).split("\n---\n"):
        if document.lstrip().startswith(SOURCE) and "\nkind: Deployment\n" in document:
            return document, yaml.safe_load(document)["spec"]["template"]["spec"]
    raise AssertionError(f"no Deployment rendered from {SOURCE}")


class TelemetryPullSecretsTests(unittest.TestCase):
    def test_telemetry_pod_uses_image_pull_secrets(self):
        _, spec = telemetry_deployment({"image": {"pullSecrets": PULL_SECRETS}})
        self.assertEqual(spec.get("imagePullSecrets"), PULL_SECRETS)

    def test_telemetry_pod_omits_pull_secrets_when_unset(self):
        _, spec = telemetry_deployment({})
        self.assertNotIn("imagePullSecrets", spec)

    def test_extra_pod_spec_pull_secrets_replace_the_top_level_ones(self):
        # Installs that worked around the missing pull secrets with
        # telemetry.extraPodSpec must keep rendering one imagePullSecrets key:
        # Kubernetes rejects a duplicate key, while PyYAML would keep the last.
        override = [{"name": "telemetry-only"}]
        raw, spec = telemetry_deployment({
            "image": {"pullSecrets": PULL_SECRETS},
            "telemetry": {"extraPodSpec": {"imagePullSecrets": override}},
        })
        self.assertEqual(raw.count("imagePullSecrets:"), 1, raw)
        self.assertEqual(spec.get("imagePullSecrets"), override)


if __name__ == "__main__":
    unittest.main(verbosity=2)
