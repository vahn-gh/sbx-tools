"""Render subscription outbounds as an Xray-core TUN or local proxy config."""

import sys


def bootstrap_dns(cfg):
    # Resolve proxy endpoints outside the tunnel so startup doesn't depend on it.
    cfg["dns"] = {"tag": "sbx-bootstrap", "servers": ["https://1.1.1.1/dns-query"]}
    cfg["routing"]["rules"].insert(0, {
        "type": "field", "inboundTag": ["sbx-bootstrap"], "outboundTag": "direct",
    })
    for out in cfg["outbounds"]:
        if out["tag"] != "direct":
            out.setdefault("streamSettings", {}).setdefault("sockopt", {})["domainStrategy"] = "ForceIPv4v6"


def tun_inbound():
    # Keep the physical default route available to Xray's bound outbound sockets.
    # Darwin expands /0 itself; Linux needs more-specific routes to win over /0.
    routes = (["0.0.0.0/0", "::/0"] if sys.platform == "darwin"
              else ["0.0.0.0/1", "128.0.0.0/1", "::/1", "8000::/1"])
    return {
        "tag": "tun-in", "protocol": "tun", "port": 0,
        "settings": {
            "gateway": ["172.19.0.1/30", "fdfe:dcba:9876::1/126"],
            "mtu": 1400,
            "autoSystemRoutingTable": routes,
            "autoOutboundsInterface": "auto",
        },
        "sniffing": {"enabled": True, "destOverride": ["http", "tls", "quic"], "routeOnly": True},
    }


def outbound(node):
    protocol = node["type"]
    endpoint = {"address": node["server"], "port": node["server_port"]}
    stream = {}
    if protocol in ("vless", "vmess"):
        user = {"id": node["uuid"]}
        if protocol == "vless":
            user["encryption"] = "none"
            if "flow" in node:
                user["flow"] = node["flow"]
        else:
            user.update(alterId=node["alter_id"], security=node["security"])
        settings = {"vnext": [{**endpoint, "users": [user]}]}
    elif protocol in ("trojan", "shadowsocks"):
        endpoint["password"] = node["password"]
        if protocol == "shadowsocks":
            endpoint["method"] = node["method"]
        settings = {"servers": [endpoint]}
    elif protocol == "hysteria2":
        protocol = "hysteria"
        settings = {**endpoint, "version": 2}
        stream.update(network="hysteria", hysteriaSettings={"version": 2, "auth": node["password"]})
        if "obfs" in node:
            obfs = node["obfs"]
            if obfs["type"] != "salamander":
                raise ValueError("unsupported Xray Hysteria2 obfuscation")
            stream["finalmask"] = {"udp": [{"type": "salamander", "settings": {"password": obfs["password"]}}]}
    else:
        raise ValueError(f"unsupported Xray protocol: {protocol}")

    if tls := node.get("tls"):
        if tls.get("insecure"):
            raise ValueError("Xray no longer supports allowInsecure; use --core sing-box for this node")
        security = {"serverName": tls["server_name"]}
        if "utls" in tls:
            security["fingerprint"] = tls["utls"]["fingerprint"]
        if reality := tls.get("reality"):
            security.update(publicKey=reality["public_key"], shortId=reality["short_id"])
            stream.update(security="reality", realitySettings=security)
        else:
            if "alpn" in tls:
                security["alpn"] = tls["alpn"]
            stream.update(security="tls", tlsSettings=security)

    if transport := node.get("transport"):
        network = transport["type"]
        if network == "http":
            raise ValueError("Xray no longer supports legacy HTTP/2 transport; use --core sing-box for this node")
        if network == "ws":
            transport_settings = {"path": transport["path"], "host": transport["headers"]["Host"]}
        elif network == "grpc":
            transport_settings = {"serviceName": transport["service_name"]}
        else:  # HTTPUpgrade and XHTTP use the same field names as the parsed transport.
            transport_settings = {k: v for k, v in transport.items() if k != "type"}
        stream.update(network=network)
        stream[f"{network}Settings"] = transport_settings

    result = {"tag": node["tag"], "protocol": protocol, "settings": settings}
    if stream:
        result["streamSettings"] = stream
    return result


def config(outbounds, country, suffixes, tun=False):
    tags = [out["tag"] for out in outbounds]
    rules = []
    if suffixes:
        rules.append({"type": "field", "domain": [f"domain:{t}" for t in suffixes], "outboundTag": "direct"})
    ips = ["geoip:private"]
    if country != "none":
        ips.append(f"geoip:{country}")
    rules.append({"type": "field", "ip": ips, "outboundTag": "direct"})

    cfg = {
        "log": {"loglevel": "warning"},
        "api": {"tag": "sbx-api", "listen": "127.0.0.1:9091", "services": ["RoutingService"]},
        "inbounds": [
            {"listen": "127.0.0.1", "port": 2080, "protocol": "socks", "settings": {"udp": True}},
            {"listen": "127.0.0.1", "port": 2081, "protocol": "http"},
        ],
        "outbounds": [*outbounds, {"tag": "direct", "protocol": "freedom"}],
        # Don't resolve proxied hostnames locally just to check the IP rules.
        "routing": {"domainStrategy": "AsIs", "rules": rules},
        "observatory": {
            "subjectSelector": tags,
            "probeURL": "https://www.gstatic.com/generate_204",
            "probeInterval": "3m",
            "enableConcurrency": True,
        },
    }
    cfg["routing"]["balancers"] = [{
        "tag": "auto", "selector": tags, "strategy": {"type": "leastPing"}, "fallbackTag": tags[0],
    }]
    rules.append({"type": "field", "network": "tcp,udp", "balancerTag": "auto"})
    if tun:
        cfg["inbounds"].append(tun_inbound())
        bootstrap_dns(cfg)
    return cfg
