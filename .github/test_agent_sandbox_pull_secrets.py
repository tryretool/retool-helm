"""The agent sandbox job template must carry image.pullSecrets like every other Retool pod."""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml


ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True

OPTION_FILE = "charts/retool/ci/test-agent-sandbox-enabled-option.yaml"
JOB_TEMPLATE = "retool-agent-sandbox-job-template"
PULL_SECRETS = [{"name": "registry-a"}, {"name": "registry-b"}]


def render(extra=None):
    command = [
        "helm", "template", "retool", "charts/retool",
        "--values", "charts/retool/ci/test-install-values.yaml",
        "--values", OPTION_FILE,
    ]
    with tempfile.TemporaryDirectory() as tmp:
        if extra is not None:
            path = Path(tmp) / "extra.yaml"
            path.write_text(yaml.safe_dump(extra))
            command.extend(("--values", str(path)))
        output = subprocess.check_output(command, cwd=ROOT, text=True)
    return [m for m in yaml.safe_load_all(output) if m]


def job_pod_spec(manifests):
    configmap = next(
        m for m in manifests if m["kind"] == "ConfigMap" and m["metadata"]["name"] == JOB_TEMPLATE
    )
    job = json.loads(configmap["data"]["job-template.json"])
    return job["spec"]["template"]["spec"]


class AgentSandboxPullSecretsTests(unittest.TestCase):
    def test_job_template_uses_image_pull_secrets(self):
        spec = job_pod_spec(render({"image": {"pullSecrets": PULL_SECRETS}}))
        self.assertEqual(spec.get("imagePullSecrets"), PULL_SECRETS)

    def test_job_template_omits_pull_secrets_when_unset(self):
        spec = job_pod_spec(render())
        self.assertNotIn("imagePullSecrets", spec)


if __name__ == "__main__":
    unittest.main()
