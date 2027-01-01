import json
import unittest
from subprocess import CompletedProcess
from unittest.mock import Mock, patch

import xray_status


class XrayStatusTest(unittest.TestCase):
    def setUp(self):
        self.path = Mock()
        stat = self.path.stat.return_value
        stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns, stat.st_ctime_ns = 1, 2, 3, 4, 5
        self.path.read_bytes.return_value = json.dumps(
            {
                "api": {"tag": "sbx-api"},
                "routing": {"balancers": [{"tag": "auto", "fallbackTag": "Paris"}]},
                "outbounds": [
                    {"tag": "Paris", "settings": {"password": "private"}},
                    {"tag": "direct"},
                    {"tag": "DE | Köln #2"},
                ],
            }
        ).encode()
        self.running = CompletedProcess([], 0, "state = running\n\tpid = 42\n")
        self.server = "127.0.0.1:9091"

    def test_only_public_tags_and_selection_reach_status(self):
        balancer = {
            "override": {"target": "Paris"},
            "principleTarget": {"tag": ["DE | Köln #2"]},
        }
        api = CompletedProcess(
            [], 0, json.dumps({"balancer": balancer, "extra": "private"})
        )
        sockets = CompletedProcess(
            [], 0, "p42\nn[ctl com.apple.net.utun_control id 4 unit 3]\n"
        )
        with patch.object(
            xray_status, "query", side_effect=[self.running, api, sockets]
        ) as query:
            result = xray_status.status(self.path, self.server)

        self.assertIn("42", query.call_args.args)
        self.assertEqual(
            result,
            {
                "core": "on",
                "tun": "on",
                "configID": "1:2:3:4:5",
                "tunnels": ["Paris", "DE | Köln #2"],
                "current": {"mode": "manual", "name": "Paris"},
            },
        )

    def test_selection_precedence_and_no_fallback_on_api_failure(self):
        index = xray_status.read_index(self.path)
        automatic = {"principleTarget": {"tag": ["DE | Köln #2"]}}
        self.assertEqual(
            xray_status.current_server(automatic, index),
            {"mode": "automatic", "name": "DE | Köln #2"},
        )
        self.assertEqual(
            xray_status.current_server({}, index), {"mode": "fallback", "name": "Paris"}
        )
        self.assertIsNone(xray_status.current_server({}, None))
        self.assertIsNone(xray_status.current_server(None, index))

    def test_exact_selection_uses_the_private_index_and_one_literal_argument(self):
        self.path.read_bytes.side_effect = PermissionError
        name = "--core=DE | Köln #2"
        index = {"identity": [1, 2, 3, 4, 5], "tunnels": [name, "auto"]}

        with (
            patch.object(xray_status, "INDEX") as cache,
            patch.object(xray_status, "query", return_value=CompletedProcess([], 0)) as query,
        ):
            cache.read_bytes.return_value = json.dumps(index).encode()

            for target in index["tunnels"]:
                self.assertTrue(xray_status.select_server(self.path, self.server, "1:2:3:4:5", target))
                query.assert_called_with(
                    "xray", "api", "bo", "--server", self.server, "-b", "auto", "--", target
                )

    def test_selection_rejects_stale_unknown_or_partial_targets_before_api_call(self):
        with patch.object(xray_status, "query") as query:
            for name in ("", "paris", "Par", "direct", "Berlin"):
                self.assertFalse(xray_status.select_server(self.path, self.server, "1:2:3:4:5", name))

            self.assertFalse(xray_status.select_server(self.path, self.server, "old", "Paris"))
            query.assert_not_called()

    def test_selection_failure_and_timeout_are_not_success(self):
        with patch.object(xray_status, "query", side_effect=[None, CompletedProcess([], 1)]):
            for _ in range(2):
                self.assertFalse(xray_status.select_server(self.path, self.server, "1:2:3:4:5", "Paris"))

    def test_service_state_is_independent_of_api_availability(self):
        stopped = CompletedProcess(
            [], 113, "", 'Could not find service "homebrew.mxcl.xray"'
        )
        denied = CompletedProcess([], 1, "", "Operation not permitted")
        proxy = CompletedProcess([], 0, "p42\nn127.0.0.1:9091\n")
        for service, sockets, core, tun in (
            (stopped, None, "off", "off"),
            (CompletedProcess([], 113, "", ""), None, "off", "off"),
            (CompletedProcess([], 0, "state = waiting", ""), None, "off", "off"),
            (denied, None, "unknown", "unknown"),
            (self.running, denied, "on", "unknown"),
            (self.running, proxy, "on", "off"),
        ):
            with (
                self.subTest(core=core, tun=tun),
                patch.object(
                    xray_status, "query", side_effect=[service, None, sockets]
                ),
            ):
                result = xray_status.status(self.path, self.server)
                self.assertEqual((result["core"], result["tun"]), (core, tun))
                self.assertIsNone(result["current"])
                self.assertEqual(result["tunnels"], ["Paris", "DE | Köln #2"])

    def test_incompatible_api_output_does_not_imply_selection(self):
        for output in ("invalid JSON", "[]", "{}", '{"balancer":false}'):
            with self.subTest(output=output):
                self.assertIsNone(
                    xray_status.read_balancer(CompletedProcess([], 0, output))
                )

    def test_protected_config_requires_a_matching_private_index(self):
        config = json.loads(self.path.read_bytes())
        self.path.read_bytes.side_effect = PermissionError
        stat = self.path.stat.return_value
        index = xray_status.tunnel_index(config, [1, 2, 3, 4, 5])
        self.assertNotIn("private", json.dumps(index))

        with patch.object(xray_status, "INDEX") as cache:
            cache.read_bytes.return_value = json.dumps(index).encode()
            self.assertEqual(xray_status.read_index(self.path), index)
            stat.st_mtime_ns += 1
            self.assertIsNone(xray_status.read_index(self.path))
            cache.read_bytes.side_effect = FileNotFoundError
            self.assertIsNone(xray_status.read_index(self.path))

    def test_empty_list_is_not_an_unavailable_list(self):
        config = json.loads(self.path.read_bytes())
        config["outbounds"] = [{"tag": "direct"}]
        self.path.read_bytes.return_value = json.dumps(config).encode()
        index = xray_status.read_index(self.path)
        self.assertEqual(index["tunnels"], [])
        self.assertIsNone(xray_status.current_server({}, index))
        self.path.read_bytes.return_value = b"{}"
        self.assertIsNone(xray_status.read_index(self.path))
