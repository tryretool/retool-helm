"""image.registry must prefix every Retool image and leave third-party images alone."""

import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml


ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True

OPTION_FILES = [
    "charts/retool/ci/test-install-values.yaml",
    "charts/retool/ci/test-agent-sandbox-enabled-option.yaml",
    "charts/retool/ci/test-js-executor-enabled-option.yaml",
    "charts/retool/ci/test-code-executor-enabled-option.yaml",
    "charts/retool/ci/test-telemetry-placement-option.yaml",
]
REGISTRY = "123456789012.dkr.ecr.us-west-2.amazonaws.com"
RETOOL_REPOSITORIES = {
    "tryretool/backend",
    "tryretool/code-executor-service",
    "tryretool/js-executor-service",
    "tryretool/agent-sandbox-service",
    "tryretool/telemetry",
}
JSON_IMAGE = re.compile(r'"image":\s*"([^"]+)"')


def render(extra=None):
    command = ["helm", "template", "retool", "charts/retool"]
    for option in OPTION_FILES:
        command.extend(("--values", option))
    with tempfile.TemporaryDirectory() as tmp:
        if extra is not None:
            path = Path(tmp) / "extra.yaml"
            path.write_text(yaml.safe_dump(extra))
            command.extend(("--values", str(path)))
        output = subprocess.check_output(command, cwd=ROOT, text=True)
    return [m for m in yaml.safe_load_all(output) if m]


def images(node):
    """Every container image, including ones inside JSON strings such as the sandbox job template."""
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "image" and isinstance(value, str):
                yield value
            else:
                yield from images(value)
    elif isinstance(node, list):
        for value in node:
            yield from images(value)
    elif isinstance(node, str) and '"image"' in node:
        yield from JSON_IMAGE.findall(node)


def repository(image):
    name = image.split("@")[0]
    head, _, tail = name.rpartition(":")
    return head if head and "/" not in tail else name


def repositories(manifests):
    return {repository(image) for m in manifests for image in images(m)}


class ImageRegistryTests(unittest.TestCase):
    def test_unset_registry_pulls_from_docker_hub(self):
        self.assertLessEqual(RETOOL_REPOSITORIES, repositories(render()))

    def test_registry_prefixes_every_retool_image(self):
        repos = repositories(render({"image": {"registry": REGISTRY}}))
        self.assertLessEqual({f"{REGISTRY}/{r}" for r in RETOOL_REPOSITORIES}, repos)
        self.assertFalse(repos & RETOOL_REPOSITORIES, "a Retool image skipped the registry")

    def test_registry_leaves_third_party_images_alone(self):
        repos = repositories(render({"image": {"registry": REGISTRY}}))
        self.assertIn("busybox", repos)
        self.assertIn("ghcr.io/smarter-project/smarter-device-manager", repos)

    def test_trailing_slash_is_trimmed(self):
        repos = repositories(render({"image": {"registry": f"{REGISTRY}/"}}))
        self.assertIn(f"{REGISTRY}/tryretool/backend", repos)

    def test_repository_with_host_is_not_prefixed_again(self):
        override = "other.example.com:5000/custom/code-executor"
        repos = repositories(render({
            "image": {"registry": REGISTRY},
            "codeExecutor": {"image": {"repository": override}},
        }))
        self.assertIn(override, repos)
        self.assertNotIn(f"{REGISTRY}/{override}", repos)


if __name__ == "__main__":
    unittest.main()
