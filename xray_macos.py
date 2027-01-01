"""One-shot macOS authorization for the menu bar. Run this module as the user."""

import json
from pathlib import Path
import plistlib
import stat
import subprocess
import sys

from xray_status import config_id, config_identity, read_index, tunnel_index

CONFIGS = {Path(prefix) / "etc/xray/config.json" for prefix in ("/opt/homebrew", "/usr/local")}
JOB = Path("/Library/LaunchDaemons/homebrew.mxcl.xray.plist")
TARGET = "system/homebrew.mxcl.xray"
CANCELLED, STALE, MISSING_JOB, DENIED = 11, 12, 13, 14

# Pass the command as data, not AppleScript source. macOS owns the password dialog.
AUTHORIZE = """on run argv
    try
        return do shell script (item 1 of argv) with administrator privileges without altering line endings
    on error number code
        if code is -128 or code is -60006 then return "SBX_CANCELLED"
        error "Authorization or command failed" number code
    end try
end run"""


def authorize(command):
    result = subprocess.run(
        ["/usr/bin/osascript", "-e", AUTHORIZE, command],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120,
    )

    if result.returncode:
        raise RuntimeError("Administrator action failed")

    if result.stdout.strip() == b"SBX_CANCELLED":
        raise SystemExit(CANCELLED)

    return result.stdout


def checked_config(path, expected_id):
    if path not in CONFIGS or path.resolve() != path or not path.is_file():
        raise SystemExit(STALE)

    index = read_index(path)

    if not index or config_id(index) != expected_id:
        raise SystemExit(STALE)

    return index


def check_descriptor(path, index):
    # Check the open descriptor after the prompt, not just the filename before it.
    device, inode, size, modified, changed = index["identity"]
    identity = f"{device}:{inode}:{size}:{modified // 10**9}:{changed // 10**9}"

    return (
        f"exec 3< {path}\n"
        f"[ \"$(/usr/bin/stat -f '%d:%i:%z:%m:%c' <&3)\" = '{identity}' ] || exit 1\n"
    )


def read_probe_config(filename, expected_id):
    path = Path(filename)
    index = checked_config(path, expected_id)

    try:
        data = path.read_bytes()
    except PermissionError:
        try:
            data = authorize(check_descriptor(path, index) + "/bin/cat <&3")
        except (OSError, RuntimeError, subprocess.TimeoutExpired):
            raise SystemExit(DENIED) from None

    config = json.loads(data)

    if tunnel_index(config, config_identity(path)) != index:
        raise SystemExit(STALE)

    return config


def change_power(action, path, expected_id):
    if action == "--stop":
        authorize(
            f"/bin/launchctl disable {TARGET} || exit 1\n"
            f"/bin/launchctl bootout {TARGET} || [ $? -eq 113 ]"
        )

        return

    if action != "--start":
        raise ValueError("Unknown power action")

    index = checked_config(path, expected_id)

    if not JOB.exists():
        raise SystemExit(MISSING_JOB)

    info = JOB.lstat()

    if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o022:
        raise PermissionError("Unsafe Xray job")

    job = plistlib.loads(JOB.read_bytes())
    prefix = path.parents[2]
    programs = {str(prefix / "opt/xray/bin/xray"), str(prefix / "bin/xray")}
    # Earlier app builds installed a protected Xray service. Keep that service usable.
    runtime = Path("/private/var/db/io.github.vahn-gh.sbx")

    if (runtime / "config.json").exists() and (runtime / "config.json").samefile(path):
        programs.add(str(runtime / "xray"))

    arguments = job.get("ProgramArguments")

    if (
        job.get("Label") != JOB.stem
        or "Program" in job
        or not isinstance(arguments, list)
        or not arguments
        or arguments[0] not in programs
    ):
        raise PermissionError("Unexpected Xray job")

    # Keep the installed job on disk across stops. Do not execute brew, sbx or Python as root.
    authorize(
        check_descriptor(path, index)
        + f"/bin/launchctl enable {TARGET} || exit 1\n"
        + f"if /bin/launchctl print {TARGET} >/dev/null 2>&1; then\n"
        + f"    /bin/launchctl kickstart {TARGET}\n"
        + "else\n"
        + f"    /bin/launchctl bootstrap system {JOB}\n"
        + f"fi || {{ /bin/launchctl disable {TARGET}; exit 1; }}"
    )


if __name__ == "__main__":
    try:
        change_power(sys.argv[1], Path(sys.argv[2]), sys.argv[3])
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired, plistlib.InvalidFileException):
        sys.exit(1)
