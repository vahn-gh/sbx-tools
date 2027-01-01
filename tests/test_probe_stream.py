import io
import json
import unittest
from contextlib import redirect_stdout
from unittest.mock import Mock, patch

import xray_probe


class ProbeStreamTest(unittest.TestCase):
    def run_stream(self, stopped=False, selected=None):
        config = {"outbounds": [
            {"tag": "Berlin", "protocol": "vless", "password": "private"},
            {"tag": "DE | Köln", "protocol": "vless"},
            {"tag": "direct"},
        ]}
        argv = ["probe", "", "", "0", "1", "1", "unused", "--jsonl"]
        if selected is not None:
            argv.extend(["--app-config", "synthetic", "config-id"])

        output = io.StringIO()
        worker = Mock(stdin=io.StringIO())
        worker.poll.return_value = 1 if stopped else None
        def probe_config(nodes, uplink):
            return {}, {node["tag"]: i for i, node in enumerate(nodes, 1)}

        with (
            patch.object(xray_probe.sys, "argv", argv),
            patch.object(xray_probe.sys, "stdin", io.StringIO(json.dumps(config if selected is None else selected))),
            patch("xray_macos.read_probe_config", return_value=config) as read_config,
            patch.object(xray_probe.signal, "signal"),
            patch.object(xray_probe, "probe_config", side_effect=probe_config),
            patch.object(xray_probe, "wait_for_listeners"),
            patch.object(xray_probe.subprocess, "Popen") as launch,
            patch.object(xray_probe, "ThreadPoolExecutor") as pool,
            patch.object(xray_probe, "as_completed", side_effect=lambda tasks: reversed(list(tasks))),
            patch.object(xray_probe, "log"),
            redirect_stdout(output),
        ):
            launch.return_value.__enter__.return_value = worker
            pool.return_value.__enter__.return_value.submit.side_effect = [
                Mock(result=lambda: "42"), Mock(result=lambda: "dead"),
            ]
            code = xray_probe.main()

            if selected == []:
                read_config.assert_not_called()

            if selected is not None and code != 0:
                launch.assert_not_called()

        self.assertNotIn("private", output.getvalue())

        return code, [json.loads(line) for line in output.getvalue().splitlines()]

    def test_streams_completion_order_without_a_buffered_table(self):
        code, events = self.run_stream()
        self.assertEqual(code, 0)
        self.assertEqual(events, [
            {"event": "start", "total": 2},
            {"event": "result", "name": "DE | Köln", "latency": None},
            {"event": "result", "name": "Berlin", "latency": 42},
            {"event": "complete"},
        ])

    def test_app_probes_only_the_requested_exact_names(self):
        code, events = self.run_stream(selected=["DE | Köln"])
        self.assertEqual(code, 0)
        self.assertEqual(events, [
            {"event": "start", "total": 1},
            {"event": "result", "name": "DE | Köln", "latency": 42},
            {"event": "complete"},
        ])

    def test_empty_or_stale_selection_never_starts_a_worker(self):
        for selected, code in (([], 1), (["Berlin", "missing"], 12), (["direct"], 12)):
            self.assertEqual(self.run_stream(selected=selected), (code, []))

    def test_worker_failure_cannot_signal_completion(self):
        code, events = self.run_stream(stopped=True)
        self.assertEqual(code, 1)
        self.assertEqual([event["event"] for event in events], ["start", "result", "result"])
