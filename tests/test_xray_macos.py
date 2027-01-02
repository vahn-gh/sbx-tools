import json
import plistlib
import stat
import unittest
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import Mock, patch

import xray_macos as mac
from xray_status import tunnel_index


class MacAuthorizationTests(unittest.TestCase):
    def setUp(self):
        self.path = Path("/opt/homebrew/etc/xray/config.json")
        self.config = {
            "api": {"tag": "sbx-api"},
            "routing": {"balancers": [{"tag": "auto"}]},
            "outbounds": [{"tag": "Paris", "password": "synthetic-secret"}],
        }
        identity = [1, 2, 3, 4000000000, 5000000000]
        self.index = tunnel_index(self.config, identity)
        self.config_id = mac.config_id(self.index)
        self.data = json.dumps(self.config).encode()
        self.run = self.mock(
            mac.subprocess, "run", return_value=CompletedProcess([], 0, b"")
        )
        self.mock(Path, "resolve", return_value=self.path)
        self.mock(Path, "is_file", return_value=True)
        self.read = self.mock(Path, "read_bytes", return_value=self.data)
        self.mock(mac, "read_index", return_value=self.index)
        self.identity = self.mock(mac, "config_identity", return_value=identity)
        self.job = self.mock(mac, "job_path").return_value
        self.job.stem = "homebrew.mxcl.xray"
        self.job.__str__.return_value = (
            "/Library/LaunchDaemons/homebrew.mxcl.xray.plist"
        )
        self.job.lstat.return_value = Mock(st_mode=stat.S_IFREG | 0o644, st_uid=0)
        self.job.read_bytes.return_value = plistlib.dumps(
            {
                "Label": self.job.stem,
                "ProgramArguments": [
                    "/opt/homebrew/opt/xray/bin/xray",
                    "run",
                    "--config",
                    str(self.path),
                ],
            }
        )
        self.mock(Path, "exists", return_value=False)

    def mock(self, obj, name, **options):
        change = patch.object(obj, name, **options)
        self.addCleanup(change.stop)

        return change.start()

    def test_readable_config_does_not_prompt(self):
        self.assertEqual(mac.read_probe_config(self.path, self.config_id), self.config)
        self.run.assert_not_called()

    def test_private_read_only_prompts_for_config_not_probe(self):
        self.read.side_effect = PermissionError
        self.run.return_value.stdout = self.data
        self.assertEqual(mac.read_probe_config(self.path, self.config_id), self.config)
        self.run.assert_called_once()
        args = self.run.call_args.args[0]
        self.assertEqual(args[0], "/usr/bin/osascript")
        self.assertIn("with administrator privileges", args[2])
        self.assertIn("/bin/cat <&3", args[3])
        self.assertNotIn("python", args[3])
        self.assertNotIn("synthetic-secret", str(args))

    def test_stale_config_and_unexpected_paths_never_prompt(self):
        for path, identity in (
            (self.path, "stale"),
            ("/other/config.json", self.config_id),
        ):
            with self.assertRaises(SystemExit) as error:
                mac.read_probe_config(path, identity)

            self.assertEqual(error.exception.code, mac.STALE)

        self.run.assert_not_called()

    def test_config_changed_during_prompt_is_discarded(self):
        self.read.side_effect = PermissionError
        self.run.return_value.stdout = self.data
        self.identity.return_value = [1, 2, 3, 4, 6]

        with self.assertRaises(SystemExit) as error:
            mac.read_probe_config(self.path, self.config_id)

        self.assertEqual(error.exception.code, mac.STALE)

    def test_cancelled_authorization_does_not_retry(self):
        self.run.return_value.stdout = b"SBX_CANCELLED\n"

        with self.assertRaises(SystemExit) as error:
            mac.change_power("--stop", self.path, "")

        self.assertEqual(error.exception.code, mac.CANCELLED)
        self.run.assert_called_once()

    def test_missing_and_untrusted_jobs_do_not_prompt(self):
        self.job.exists.return_value = False

        with self.assertRaises(SystemExit) as error:
            mac.change_power("--start", self.path, self.config_id)

        self.assertEqual(error.exception.code, mac.MISSING_JOB)
        self.job.exists.return_value = True
        self.job.lstat.return_value.st_uid = 501

        with self.assertRaises(PermissionError):
            mac.change_power("--start", self.path, self.config_id)

        self.job.lstat.return_value.st_uid = 0
        self.job.read_bytes.return_value = plistlib.dumps(
            {
                "Label": self.job.stem,
                "ProgramArguments": ["/other/program"],
            }
        )

        with self.assertRaises(PermissionError):
            mac.change_power("--start", self.path, self.config_id)

        self.run.assert_not_called()

    def test_each_power_request_only_authorizes_the_fixed_job(self):
        mac.change_power("--start", self.path, self.config_id)
        mac.change_power("--stop", self.path, "")
        self.assertEqual(self.run.call_count, 2)
        start, stop = [call.args[0][-1] for call in self.run.call_args_list]
        self.assertIn("/bin/launchctl enable system/homebrew.mxcl.xray", start)
        self.assertIn(
            "/bin/launchctl bootstrap system /Library/LaunchDaemons/homebrew.mxcl.xray.plist",
            start,
        )
        self.assertIn("/bin/launchctl disable system/homebrew.mxcl.xray", stop)
        self.assertIn("/bin/launchctl bootout system/homebrew.mxcl.xray", stop)
        self.assertNotIn("brew services", start + stop)
        self.assertNotIn("synthetic-secret", start + stop)

    def test_tun_uses_only_fixed_job_and_refreshes_private_index(self):
        self.job.stem = "sh.brew.xray"
        self.job.read_bytes.return_value = plistlib.dumps(
            {
                "Label": self.job.stem,
                "ProgramArguments": [
                    "/opt/homebrew/opt/xray/bin/xray",
                    "run",
                    "--config",
                    str(self.path),
                ],
            }
        )
        updated = {**self.index, "identity": [1, 2, 4, 6000000001, 6000000002]}
        self.identity.return_value = updated["identity"]
        self.run.return_value.stdout = b"1:2:4:6.000000001:6.000000002\n"
        write = self.mock(mac, "write_index")
        self.assertEqual(
            mac.change_tun("--tun-off", self.path, self.config_id),
            mac.config_id(updated),
        )
        write.assert_called_once_with(updated)
        command = self.run.call_args.args[0][-1]
        self.assertIn("system/sh.brew.xray", command)
        self.assertIn("--tun-off", command)
        self.assertNotIn("synthetic-secret", command)

    def test_old_xray_cannot_enable_tun(self):
        self.mock(mac, "query", return_value=CompletedProcess([], 0, "Xray 26.11.8"))

        with self.assertRaises(SystemExit) as error:
            mac.change_tun("--tun-on", self.path, self.config_id)

        self.assertEqual(error.exception.code, mac.TUN_VERSION)
        self.run.assert_not_called()

    def test_tun_does_not_refresh_index_if_root_observed_a_different_config(self):
        self.mock(mac, "query", return_value=CompletedProcess([], 0, "Xray 26.11.9"))
        self.run.return_value.stdout = b"1:99:3:4.000000000:5.000000000\n"
        write = self.mock(mac, "write_index")

        with self.assertRaises(SystemExit) as error:
            mac.change_tun("--tun-on", self.path, self.config_id)

        self.assertEqual(error.exception.code, mac.TUN_INDEX)
        write.assert_not_called()
