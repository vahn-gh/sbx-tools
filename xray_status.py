"""macOS Xray status, private tunnel index and exact selection for the menu bar."""

import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

INDEX = Path.home() / "Library/Application Support/sbx/tunnels.json"
JOBS = tuple(
    Path("/Library/LaunchDaemons") / f"{label}.plist"
    for label in ("sh.brew.xray", "homebrew.mxcl.xray")
)


def job_path():
    return next((job for job in JOBS if job.exists()), JOBS[-1])


def config_identity(path):
    info = path.stat()

    return [info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns]


def tunnel_index(config, identity):
    if config.get("api", {}).get("tag") != "sbx-api":
        raise ValueError("Not an sbx configuration")

    auto = next(b for b in config["routing"]["balancers"] if b["tag"] == "auto")
    names = [out["tag"] for out in config["outbounds"] if out["tag"] != "direct"]

    if not all(isinstance(name, str) for name in names):
        raise ValueError("Invalid outbound tag")

    fallback = auto.get("fallbackTag")

    return {
        "identity": identity,
        "tunnels": names,
        "fallback": fallback if fallback in names else None,
    }


def save_index(path):
    # Only interactive setup supplies the config on stdin. Never write the config itself.
    identity = config_identity(path)
    index = tunnel_index(json.load(sys.stdin), identity)

    if config_identity(path) != identity:
        raise ValueError("Configuration changed during setup")

    write_index(index)


def write_index(index):
    with tempfile.NamedTemporaryFile(mode="w", dir=INDEX.parent, delete=False) as file:
        json.dump(index, file)

    os.replace(file.name, INDEX)


def read_index(path):
    try:
        identity = config_identity(path)

        try:
            index = tunnel_index(json.loads(path.read_bytes()), identity)
        except PermissionError:
            index = json.loads(INDEX.read_bytes())

        names = index["tunnels"]

        if (
            index["identity"] == identity
            and isinstance(names, list)
            and all(isinstance(name, str) for name in names)
        ):
            return index
    except (OSError, ValueError, KeyError, TypeError, AttributeError, StopIteration):
        pass

    return None


def query(*args):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=2)
    except (OSError, subprocess.TimeoutExpired, UnicodeError):
        return None


def service_state(result):
    if result is None:
        return "unknown", None

    if result.returncode:
        if result.returncode == 113 or "Could not find service " in result.stderr:
            return "off", None

        return "unknown", None

    state = re.search(r"^\s*state = (.+)$", result.stdout, re.MULTILINE)
    pid = re.search(r"^\s*pid = (\d+)$", result.stdout, re.MULTILINE)

    if state and state[1] == "running":
        return "on", pid[1] if pid else None

    if state and state[1] in ("not running", "exited", "waiting", "stopped"):
        return "off", None

    return "unknown", None


def tun_state(core, pid, sockets):
    if core == "off":
        return "off", "Xray is stopped"

    if not pid:
        return "unknown", "launchd did not report an Xray PID"

    if sockets is None or sockets.returncode:
        return "unknown", "netstat could not read kernel control sockets"

    # Unlike lsof, netstat can report kernel control socket owners for root processes.
    lines = sockets.stdout.splitlines()

    if not any("process:pid" in line and "unit" in line for line in lines):
        return "unknown", "netstat did not report kernel control socket owners"

    unreported_owner = False

    for line in lines:
        if line.startswith("kctl ") and line.rstrip().endswith(" com.apple.net.utun_control"):
            owner = re.match(r"kctl(?:\s+\S+){6}\s+.*?:(\d+)\s", line)

            if owner and owner[1] == pid:
                return "on", "Xray owns a utun socket"

            if not owner or owner[1] == "0":
                unreported_owner = True

    if unreported_owner:
        return "unknown", "netstat did not identify every utun socket owner"

    return "off", "Xray owns no utun socket"


def read_balancer(result):
    if result is None or result.returncode:
        return None

    try:
        balancer = json.loads(result.stdout)["balancer"]
    except (ValueError, KeyError, TypeError):
        return None

    return balancer if isinstance(balancer, dict) else None


def current_server(balancer, index):
    if balancer is None:
        return None

    try:
        manual = (balancer.get("override") or {}).get("target")
        tags = (balancer.get("principleTarget") or {}).get("tag")
    except AttributeError:
        return None

    if manual:
        return {"name": manual, "mode": "manual"} if isinstance(manual, str) else None

    if tags:
        if not isinstance(tags, list) or not isinstance(tags[0], str):
            return None

        return {"name": tags[0], "mode": "automatic"}

    if index and index.get("fallback") in index["tunnels"]:
        return {"name": index["fallback"], "mode": "fallback"}

    return None


def config_id(index):
    return ":".join(map(str, index["identity"]))


def select_server(path, server, expected_id, name):
    index = read_index(path)

    if (
        not index
        or config_id(index) != expected_id
        or not name
        or name == "direct"
        or name not in index["tunnels"]
    ):
        return False

    result = query("xray", "api", "bo", "--server", server, "-b", "auto", "--", name)

    return result is not None and result.returncode == 0


def status(path, server):
    index = read_index(path)
    core, pid = service_state(
        query("/bin/launchctl", "print", f"system/{job_path().stem}")
    )
    balancer = read_balancer(
        query("xray", "api", "bi", "--server", server, "-json", "auto")
    )

    if balancer is not None:
        core = "on"

    sockets = query("/usr/sbin/netstat", "-anv", "-p", "kctl") if pid else None
    tun, reason = tun_state(core, pid, sockets)

    return {
        "core": core,
        "tun": tun,
        "tunReason": reason,
        "tunnels": index["tunnels"] if index else None,
        "configID": config_id(index) if index else None,
        "current": current_server(balancer, index),
    }


if __name__ == "__main__":
    if sys.argv[1] == "--index":
        try:
            save_index(Path(sys.argv[2]))
        except (
            OSError,
            ValueError,
            KeyError,
            TypeError,
            AttributeError,
            StopIteration,
        ):
            sys.exit(
                "Could not index the sbx Xray configuration. Check the configuration and retry."
            )
    elif sys.argv[1] == "--select":
        sys.exit(0 if select_server(Path(sys.argv[2]), *sys.argv[3:]) else 1)
    else:
        print(json.dumps(status(Path(sys.argv[1]), sys.argv[2])))
