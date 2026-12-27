"""Render checks for the backend metadata-egress NetworkPolicy."""

import subprocess
import sys
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True

SOURCE = "# Source: retool/templates/metadata_egress_networkpolicy.yaml"


def render(*args):
    output = subprocess.check_output(
        [
            "helm", "template", "retool", "charts/retool",
            "--values", "charts/retool/ci/test-install-values.yaml",
            "--set", "networkPolicy.blockCloudMetadataEgress=true",
            *args,
        ],
        cwd=ROOT,
        text=True,
    )
    for document in output.split("\n---\n"):
        if SOURCE in document:
            return document
    raise AssertionError(f"no document rendered from {SOURCE}")


class MetadataEgressNetworkPolicyTests(unittest.TestCase):
    def test_in_cluster_peers_stay_reachable(self):
        # ipBlock peers do not match in-cluster endpoints on Cilium, so a
        # selector peer must be present or the policy denies DNS and Services.
        self.assertIn("- namespaceSelector: {}", render())

    def test_blocked_ranges_are_not_bypassed(self):
        # Rules are additive: an allow-all-pods peer would reopen a blocked pod range.
        for key, cidr in (("blockedRanges", "10.0.0.0/8"), ("blockedRanges6", "fd00::/8")):
            with self.subTest(key):
                document = render("--set", f"networkPolicy.{key}={{{cidr}}}")
                self.assertIn(f"- {cidr}", document)
                self.assertNotIn("namespaceSelector", document)

    def test_metadata_endpoint_is_still_blocked(self):
        self.assertIn("- 169.254.169.254/32", render())


if __name__ == "__main__":
    unittest.main()
