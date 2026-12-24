import json
import os
import subprocess
import unittest
from pathlib import Path


class SbxSystemdTest(unittest.TestCase):
    def start(self, args):
        return subprocess.run(
            ["bash", "-c", '''
                uname() { echo Linux; }
                systemctl() {
                    case "$1:${3:-}" in
                        cat:) ;;
                        show:ExecStart) printf '{ path=/usr/bin/xray ; argv[]=/usr/bin/xray run %s ; ignore_errors=no }\\n' "$XRAY_ARGS" ;;
                        show:User) echo xray ;;
                        *) return 1 ;;
                    esac
                }
                python3() { echo '{}'; }
                xray() { command cat >/dev/null; }
                sudo() {
                    if [[ "$1" == sh ]]; then
                        command cat >/dev/null
                        printf 'install %s %s %s\\n' "$5" "$6" "$7"
                    else
                        printf '%s\\n' "$*"
                    fi
                }
                export -f uname systemctl python3 xray sudo
                exec ./sbx --core xray start unused --mode proxy
            '''],
            cwd=Path(__file__).resolve().parents[1],
            env={**os.environ, "XRAY_ARGS": args, "SBX_RUN_USER": ""},
            capture_output=True,
            text=True,
        )

    def test_installs_where_the_unit_reads(self):
        for args, target in (
            ("-confdir /etc/xray/", "/etc/xray/sbx.json xray confdir"),
            ("-config /usr/local/etc/xray/config.json", "/usr/local/etc/xray/config.json xray config"),
        ):
            with self.subTest(args=args):
                result = self.start(args)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.splitlines(), [f"install {target}", "systemctl restart xray.service"])

    def test_refuses_to_guess_for_unsupported_units(self):
        for args in ("", "-config /etc/xray/a.json -config /etc/xray/b.json"):
            with self.subTest(args=args):
                result = self.start(args)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("must specify one absolute", result.stderr)
                self.assertEqual(result.stdout, "")

    def test_sing_box_cache_is_relative_to_service_working_directory(self):
        for mode in ("tun", "proxy"):
            with self.subTest(mode=mode):
                result = subprocess.run(
                    ["bash", "-c", '''
                        uname() { echo Linux; }
                        systemctl() { [[ "$*" == "cat sing-box.service" ]]; }
                        sing-box() { command cat >/dev/null; }
                        sudo() {
                            case "$1" in
                                sh) command cat ;;
                                systemctl) [[ "$*" == "systemctl restart sing-box.service" ]] ;;
                            esac
                        }
                        export -f uname systemctl sing-box sudo
                        exec ./sbx --core sing-box start /dev/stdin --mode "$1" --country none
                    ''', "_", mode],
                    cwd=Path(__file__).resolve().parents[1],
                    env={**os.environ, "SBX_RUN_USER": ""},
                    input="vless://00000000-0000-4000-8000-000000000001@example.org:443#Test\n",
                    capture_output=True,
                    text=True,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(json.loads(result.stdout)["experimental"]["cache_file"]["path"], "./cache.db")
