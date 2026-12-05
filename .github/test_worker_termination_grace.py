"""Render checks for a worker's terminationGracePeriodSeconds."""

import subprocess
import sys
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True

WORKERS = "# Source: retool/templates/deployment_workers.yaml"


def render(*settings):
    command = [
        "helm", "template", "retool", "charts/retool",
        "--values", "charts/retool/ci/test-install-values.yaml",
        "--set", "retoolos.enabled=true",
        "--set", "workflows.enabled=true",
    ]
    for setting in settings:
        command.extend(("--set", setting))
    return subprocess.check_output(command, cwd=ROOT, text=True)


def worker(output, container):
    for document in output.split("\n---\n"):
        if document.lstrip().startswith(WORKERS) and f"\n      - name: {container}\n" in document:
            return document
    raise AssertionError(f"no Deployment with container {container} rendered from {WORKERS}")


class WorkerTerminationGraceTests(unittest.TestCase):
    def test_unset_leaves_the_kubernetes_default(self):
        document = worker(render(), "retoolos-temporal-worker")
        self.assertNotIn("terminationGracePeriodSeconds", document)

    def test_set_applies_to_that_worker(self):
        document = worker(render("retoolos.worker.terminationGracePeriodSeconds=420"), "retoolos-temporal-worker")
        self.assertIn("\n      terminationGracePeriodSeconds: 420\n", document)

    def test_zero_is_kept(self):
        document = worker(render("retoolos.worker.terminationGracePeriodSeconds=0"), "retoolos-temporal-worker")
        self.assertIn("\n      terminationGracePeriodSeconds: 0\n", document)

    def test_set_does_not_leak_to_other_workers(self):
        document = worker(render("retoolos.worker.terminationGracePeriodSeconds=420"), "workflow-worker")
        self.assertNotIn("terminationGracePeriodSeconds", document)


if __name__ == "__main__":
    unittest.main()
