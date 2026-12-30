"""Render checks for backend.nodeOptions on the main backend."""

import subprocess
import sys
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True

BACKEND = "# Source: retool/templates/deployment_backend.yaml"
WORKERS = "# Source: retool/templates/deployment_workers.yaml"


def render(*settings):
    command = [
        "helm", "template", "retool", "charts/retool",
        "--values", "charts/retool/ci/test-install-values.yaml",
        "--set", "workflows.enabled=true",
    ]
    for setting in settings:
        command.extend(("--set-string", setting))
    return subprocess.check_output(command, cwd=ROOT, text=True)


def documents(output, source):
    found = [d for d in output.split("\n---\n") if d.lstrip().startswith(source)]
    if not found:
        raise AssertionError(f"nothing rendered from {source}")
    return found


class BackendNodeOptionsTests(unittest.TestCase):
    def test_unset_renders_nothing(self):
        for document in documents(render(), BACKEND):
            self.assertNotIn("NODE_OPTIONS", document)

    def test_set_reaches_the_backend_once(self):
        output = render("backend.nodeOptions=--max_old_space_size=6144")
        document = "\n".join(documents(output, BACKEND))
        self.assertEqual(document.count("name: NODE_OPTIONS"), 1)
        self.assertIn('value: "--max_old_space_size=6144"', document)

    def test_workers_keep_their_own_value(self):
        output = render("backend.nodeOptions=--max_old_space_size=6144")
        for document in documents(output, WORKERS):
            self.assertNotIn("--max_old_space_size=6144", document)

    def test_env_key_wins_without_a_duplicate(self):
        output = render(
            "backend.nodeOptions=--max_old_space_size=6144",
            "env.NODE_OPTIONS=--max_old_space_size=2048",
        )
        document = "\n".join(documents(output, BACKEND))
        # retool.env quotes the key it renders.
        self.assertEqual(document.count("NODE_OPTIONS"), 1)
        self.assertIn('- name: "NODE_OPTIONS"', document)
        self.assertNotIn("6144", document)


if __name__ == "__main__":
    unittest.main()
