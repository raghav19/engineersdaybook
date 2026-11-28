import unittest

from agent_ops.graph import build_graph

# The shape of an event that the Flux notification-controller sends to a generic Provider.
# Format: https://fluxcd.io/flux/components/notification/events/
# The metadata key starts with the name of the API group of the controller, so the code must not expect a plain `revision` key.
FLUX_EVENT = {
    "involvedObject": {
        "apiVersion": "helm.toolkit.fluxcd.io/v2",
        "kind": "HelmRelease",
        "name": "cert-manager",
        "namespace": "cert-manager",
    },
    "metadata": {"helm.toolkit.fluxcd.io/revision": "v1.21.3"},
    "severity": "error",
    "reason": "UpgradeFailed",
    "message": "Helm upgrade failed for release cert-manager/cert-manager with chart cert-manager@v1.21.3",
    "reportingController": "helm-controller",
    "timestamp": "2026-11-28T10:00:00Z",
}


class GraphSkeleton(unittest.TestCase):
    def test_nodes_run_in_order(self) -> None:
        out = build_graph().invoke({"event": FLUX_EVENT})
        self.assertEqual(out["steps"], ["intake", "diagnose", "report"])

    def test_intake_names_the_thread(self) -> None:
        out = build_graph().invoke({"event": FLUX_EVENT})
        self.assertEqual(out["thread_id"], "HelmRelease/cert-manager/cert-manager@v1.21.3")

    def test_diagnose_sets_a_cause(self) -> None:
        out = build_graph().invoke({"event": FLUX_EVENT})
        self.assertTrue(out["cause"])

    def test_runs_do_not_share_steps(self) -> None:
        graph = build_graph()
        graph.invoke({"event": FLUX_EVENT})
        out = graph.invoke({"event": FLUX_EVENT})
        self.assertEqual(out["steps"], ["intake", "diagnose", "report"])
