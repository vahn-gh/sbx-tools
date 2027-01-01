"""Probe selected Xray outbounds without changing the running service's routes."""

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import ExitStack
import json
import re
import signal
import socket
import subprocess
import sys
import time

from sbx_output import log
from xray_config import bootstrap_dns

# Bound the number of listeners and concurrent sockets even for large subscriptions.
BATCH_SIZE = 64


def matches(outbound, country, protocol):
    tag = outbound["tag"]
    label = tag.partition(" | ")[0].lower() if " | " in tag else ""
    if protocol == "hy2":
        protocol = "hysteria2"
    protocols = {label, outbound["protocol"].lower()}
    if protocol and protocol not in protocols and not (protocol == "hysteria" and "hysteria2" in protocols):
        return False
    flag = "".join(chr(ord(c) + 127365) for c in country)
    return not country or flag in tag or re.search(rf"(?<![a-z0-9]){country}(?![a-z0-9])", tag.lower()) is not None


def uplink_interface():
    # Xray leaves the physical default intact when it adds TUN routes.
    for family in (4, 6):
        if sys.platform == "darwin":
            result = subprocess.run(["route", "-n", "get", "-inet" if family == 4 else "-inet6", "default"],
                                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            match = re.search(r"^\s*interface:\s+(\S+)", result.stdout, re.MULTILINE)
            if result.returncode == 0 and match:
                return match[1]
        else:
            result = subprocess.run(["ip", "-j", f"-{family}", "route", "show", "default"],
                                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            if result.returncode == 0:
                routes = [route for route in json.loads(result.stdout) if route.get("dev")]
                if routes:
                    return min(routes, key=lambda route: route.get("metric", 0))["dev"]
    raise RuntimeError("no default uplink for Xray TUN latency tests")


def probe_config(outbounds, uplink):
    inbounds, rules, ports = [], [], {}
    with ExitStack() as reservations:
        for outbound in outbounds:
            tag = outbound["tag"]
            sock = reservations.enter_context(socket.socket())
            sock.bind(("127.0.0.1", 0))
            port = ports[tag] = sock.getsockname()[1]
            inbound = f"probe-{port}"
            inbounds.append({"tag": inbound, "listen": "127.0.0.1", "port": port, "protocol": "socks"})
            rules.append({"type": "field", "inboundTag": [inbound], "outboundTag": tag})
    config = {"log": {"loglevel": "error", "access": "none"}, "inbounds": inbounds,
              "outbounds": outbounds, "routing": {"rules": rules}}
    if uplink:
        # The temporary process has no TUN and must not go through the running core.
        config["outbounds"] = [*outbounds, {"tag": "direct", "protocol": "freedom"}]
        for out in config["outbounds"]:
            out.setdefault("streamSettings", {}).setdefault("sockopt", {})["interface"] = uplink
        bootstrap_dns(config)
    return config, ports


def wait_for_listeners(process, ports):
    deadline = time.monotonic() + 5
    for port in ports:
        while process.poll() is None and time.monotonic() < deadline:
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=0.1):
                    break
            except OSError:
                time.sleep(0.02)
        else:
            raise RuntimeError("could not start the temporary Xray probe instance")


def probe(port, url, timeout):
    result = subprocess.run([
        "curl", "--silent", "--noproxy", "", "--proxy", f"socks5h://127.0.0.1:{port}",
        "--max-time", str(timeout), "--output", "/dev/null", "--write-out", "%{http_code} %{time_total}", url,
    ], stdout=subprocess.PIPE, text=True, check=False)
    if result.returncode == 0:
        status, elapsed = result.stdout.split()
        if status == "204":
            return str(round(float(elapsed) * 1000))
    return "dead"


def emit(event, **fields):
    print(json.dumps({"event": event, **fields}), flush=True)


def interrupt_probe(signum, frame):
    # Unwind test_batch so a terminated menu bar run does not orphan Xray.
    raise KeyboardInterrupt


def test_batch(pool, nodes, url, timeout, uplink, jsonl):
    config, ports = probe_config(nodes, uplink)
    results = {}
    with subprocess.Popen(["xray", "run", "-format", "json", "-c", "/dev/stdin"],
                          stdin=subprocess.PIPE, stdout=subprocess.DEVNULL if jsonl else sys.stderr,
                          stderr=subprocess.DEVNULL if jsonl else None, text=True) as process:
        try:
            with process.stdin as stream:
                json.dump(config, stream)
            wait_for_listeners(process, ports.values())
            tasks = {pool.submit(probe, port, url, timeout): tag for tag, port in ports.items()}
            for task in as_completed(tasks):
                tag = tasks[task]
                delay = results[tag] = task.result()

                if jsonl:
                    emit("result", name=tag, latency=None if delay == "dead" else int(delay))
                elif delay == "dead":
                    log("sbx", f"  [ dead   ] {tag}", "error")
                else:
                    log("sbx", f"  [{delay:>5} ms] {tag}", "success")

            if process.poll() is not None:
                raise RuntimeError("the temporary Xray probe instance stopped unexpectedly")
        finally:
            if process.poll() is None:
                process.terminate()

                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()

    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("country")
    parser.add_argument("protocol")
    parser.add_argument("retries", type=int)
    parser.add_argument("jobs", type=int)
    parser.add_argument("timeout", type=float)
    parser.add_argument("url")
    parser.add_argument("--jsonl", action="store_true")
    parser.add_argument("--app-config", nargs=2, metavar=("PATH", "ID"))
    args = parser.parse_args()

    if args.jsonl:
        signal.signal(signal.SIGTERM, interrupt_probe)

    if args.jobs < 0 or args.timeout <= 0:
        parser.error("set JOBS to a non-negative integer and CURL_MAX to a positive timeout")

    try:
        if args.app_config:
            from xray_macos import read_probe_config

            names = json.load(sys.stdin)

            if not isinstance(names, list) or not names or not all(isinstance(name, str) for name in names):
                raise ValueError("Invalid tunnel selection")

            selected = set(names)
            config = read_probe_config(*args.app_config)
            nodes = [node for node in config["outbounds"]
                     if node["tag"] != "direct" and node["tag"] in selected]

            if len(nodes) != len(selected):
                return 12
        else:
            config = json.load(sys.stdin)
            nodes = [node for node in config["outbounds"] if node["tag"] != "direct"
                     and matches(node, args.country.lower(), args.protocol.lower())]

        if not nodes:
            raise RuntimeError("no matching Xray servers")

        if args.jsonl:
            emit("start", total=len(nodes))

        tun = any(inbound["protocol"] == "tun" for inbound in config.get("inbounds", []))
        uplink = uplink_interface() if tun else None
        workers = min(args.jobs or len(nodes), len(nodes), BATCH_SIZE)

        if not args.jsonl:
            log("sbx", f"Start: testing {len(nodes)} Xray servers ({workers} at a time, {args.timeout:g}s max each)")

        results, pending = {}, nodes
        with ThreadPoolExecutor(max_workers=workers) as pool:
            for attempt in range(args.retries + 1):
                if not pending:
                    break
                if attempt:
                    log("sbx", f"Retry {attempt}/{args.retries}: re-testing {len(pending)} dead Xray servers", "warning")
                for i in range(0, len(pending), BATCH_SIZE):
                    results.update(test_batch(pool, pending[i:i + BATCH_SIZE], args.url, args.timeout, uplink, args.jsonl))
                pending = [node for node in pending if results[node["tag"]] == "dead"]

        if args.jsonl:
            emit("complete")
        else:
            for tag, delay in results.items():
                print(f"{delay}\t{tag}")
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        log("sbx", "Error: probe failed" if args.jsonl else f"Error: {error}", "error")

        return 1
    except KeyboardInterrupt:
        return 130

    return 0


if __name__ == "__main__":
    sys.exit(main())
