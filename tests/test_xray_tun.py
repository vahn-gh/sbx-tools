import unittest
from unittest.mock import patch

import xray_config
from xray_probe import probe_config


class XrayTunTest(unittest.TestCase):
    def nodes(self):
        return [{"tag": "vless | Test", "protocol": "vless"}]

    def test_tun_routes_and_bootstrap(self):
        for platform, routes in (
            ("darwin", ["0.0.0.0/0", "::/0"]),
            ("linux", ["0.0.0.0/1", "128.0.0.0/1", "::/1", "8000::/1"]),
        ):
            with self.subTest(platform=platform), patch.object(xray_config.sys, "platform", platform):
                config = xray_config.config(self.nodes(), "none", [], tun=True)
                tun = next(i for i in config["inbounds"] if i["protocol"] == "tun")
                self.assertEqual(tun["settings"]["autoSystemRoutingTable"], routes)
                self.assertEqual(tun["settings"]["autoOutboundsInterface"], "auto")
                self.assertTrue(tun["sniffing"]["routeOnly"])
                self.assertEqual(config["routing"]["rules"][0]["inboundTag"], [config["dns"]["tag"]])
                self.assertEqual(config["routing"]["rules"][0]["outboundTag"], "direct")
                self.assertEqual(config["outbounds"][0]["streamSettings"]["sockopt"]["domainStrategy"], "ForceIPv4v6")

    def test_proxy_mode_does_not_set_system_routes(self):
        config = xray_config.config(self.nodes(), "none", [], tun=False)
        self.assertEqual([i["protocol"] for i in config["inbounds"]], ["socks", "http"])
        self.assertNotIn("dns", config)

    def test_probes_use_uplink_without_creating_a_tun(self):
        config, ports = probe_config(self.nodes(), "eth0")
        self.assertEqual(set(ports), {"vless | Test"})
        self.assertEqual([i["protocol"] for i in config["inbounds"]], ["socks"])
        self.assertEqual(config["routing"]["rules"][0]["outboundTag"], "direct")
        for outbound in config["outbounds"]:
            self.assertEqual(outbound["streamSettings"]["sockopt"]["interface"], "eth0")


if __name__ == "__main__":
    unittest.main()
