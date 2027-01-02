"""One-shot macOS authorization for the menu bar. Run this module as the user."""

import json
import plistlib
import re
import shlex
import stat
import subprocess
import sys
from pathlib import Path

from xray_config import bootstrap_dns, tun_inbound
from xray_status import (
    config_id,
    config_identity,
    job_path,
    query,
    read_index,
    tunnel_index,
    write_index,
)

CONFIGS = {
    Path(prefix) / "etc/xray/config.json" for prefix in ("/opt/homebrew", "/usr/local")
}
CANCELLED, STALE, MISSING_JOB, DENIED = 11, 12, 13, 14
INVALID_JOB, TUN_CONFIG, TUN_RESTART, TUN_ROLLBACK, TUN_INDEX = 15, 16, 17, 18, 19
ENABLE, DISABLE, BOOTSTRAP, BOOTOUT, KICKSTART, TUN_VERSION = 20, 21, 22, 23, 24, 25
STAT_FORMAT = "%d:%i:%z:%.9Fm:%.9Fc"


def descriptor_id(index):
    device, inode, size, modified, changed = index["identity"]

    return f"{device}:{inode}:{size}:{modified // 10**9}.{modified % 10**9:09}:{changed // 10**9}.{changed % 10**9:09}"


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
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        timeout=120,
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


def check_descriptor(path, index, mismatch="exit 1"):
    # Check the open descriptor after the prompt, not just the filename before it.
    return (
        f"exec 3< {path}\n"
        f"[ \"$(/usr/bin/stat -f '{STAT_FORMAT}' <&3)\" = '{descriptor_id(index)}' ] "
        f"|| {{ {mismatch}; }}\n"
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


def checked_job(path, job_path):
    if not job_path.exists():
        raise SystemExit(MISSING_JOB)

    info = job_path.lstat()

    if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o022:
        raise PermissionError("Unsafe Xray job")

    job = plistlib.loads(job_path.read_bytes())
    prefix = path.parents[2]
    programs = {str(prefix / "opt/xray/bin/xray"), str(prefix / "bin/xray")}
    # Earlier app builds installed a protected Xray service. Keep that service usable.
    runtime = Path("/private/var/db/io.github.vahn-gh.sbx")

    if (runtime / "config.json").exists() and (runtime / "config.json").samefile(path):
        programs.add(str(runtime / "xray"))

    arguments = job.get("ProgramArguments")

    if (
        job.get("Label") != job_path.stem
        or "Program" in job
        or not isinstance(arguments, list)
        or not arguments
        or arguments[0] not in programs
    ):
        raise PermissionError("Unexpected Xray job")

    return arguments


def change_power(action, path, expected_id):
    job = job_path()
    target = f"system/{job.stem}"

    if action == "--stop":
        command = (
            f"/bin/launchctl disable {target} >/dev/null || {{ echo DISABLE; exit; }}\n"
            f"/bin/launchctl bootout {target} >/dev/null || [ $? -eq 113 ] || echo BOOTOUT"
        )
    elif action == "--start":
        index = checked_config(path, expected_id)
        checked_job(path, job)
        # Keep the job on disk across stops. Do not execute brew, sbx or Python as root.
        command = (
            check_descriptor(path, index, "echo STALE; exit")
            + f"/bin/launchctl enable {target} >/dev/null || {{ echo ENABLE; exit; }}\n"
            + "failure=\n"
            + f"if /bin/launchctl print {target} >/dev/null 2>&1; then\n"
            + f"    /bin/launchctl kickstart {target} >/dev/null || failure=KICKSTART\n"
            + "else\n"
            + f"    /bin/launchctl bootstrap system {job} >/dev/null || failure=BOOTSTRAP\n"
            + "fi\n"
            + f'if [ -n "$failure" ]; then /bin/launchctl disable {target} >/dev/null; echo "$failure"; fi'
        )
    else:
        raise ValueError("Unknown power action")

    result = authorize(command).strip()
    failures = {
        b"STALE": STALE,
        b"ENABLE": ENABLE,
        b"DISABLE": DISABLE,
        b"BOOTSTRAP": BOOTSTRAP,
        b"BOOTOUT": BOOTOUT,
        b"KICKSTART": KICKSTART,
    }

    if result:
        raise SystemExit(failures.get(result, 1))


# Fixed system Perl program: no Homebrew executable, bundled script, or config data
# is run as root. Keep the existing inode, ownership, permissions and legacy hard link.
EDIT_TUN = r"""
use strict;
use warnings;
use Fcntl qw(O_RDWR O_NOFOLLOW LOCK_EX);
use JSON::PP;

my ($path, $target, $expected, $direction, $preset) = @ARGV;
delete @ENV{qw(IFS CDPATH ENV BASH_ENV)};
$ENV{PATH} = '/usr/bin:/bin';
$path =~ m{\A(/(?:opt/homebrew|usr/local)/etc/xray/config\.json)\z} or die;
$path = $1;
$target =~ m{\A(system/(?:sh\.brew|homebrew\.mxcl)\.xray)\z} or die;
$target = $1;

sub identity {
    my ($file) = @_;
    my $pid = open(my $output, '-|');
    defined $pid or die;
    if (!$pid) {
        open STDIN, '<&', $file or die;
        exec '/usr/bin/stat', '-f', '%d:%i:%z:%.9Fm:%.9Fc';
        die;
    }
    my $value = <$output>;
    close $output or die;
    chomp $value;
    return $value;
}

sub rewrite {
    my ($file, $bytes) = @_;
    my ($length) = length($bytes) =~ /\A([0-9]+)\z/;
    seek($file, 0, 0) or die;
    my $offset = 0;
    while ($offset < $length) {
        my $written = syswrite($file, $bytes, $length - $offset, $offset);
        $written or die;
        $offset += $written;
    }
    truncate($file, $length) or die;
}

my ($file, $original, $replacement);
eval {
    sysopen($file, $path, O_RDWR | O_NOFOLLOW) or die;
    -f $file && flock($file, LOCK_EX) or die;
    if (identity($file) ne $expected) { print "STALE\n"; exit }
    $original = do { local $/; <$file> };
    my $config = decode_json($original);
    ($config->{api}{tag} // '') eq 'sbx-api' or die;
    my @inbounds = grep { ($_->{protocol} // '') ne 'tun' } @{$config->{inbounds}};
    if ($direction eq '--tun-on') {
        my $defaults = decode_json($preset);
        my @existing = grep { ($_->{protocol} // '') eq 'tun' } @{$config->{inbounds}};
        if (@existing) {
            push @inbounds, @existing;
        } else {
            !grep { ($_->{tag} // '') eq 'tun-in' } @inbounds or die;
            push @inbounds, $defaults->{inbound};
        }
        if (!exists $config->{dns}) {
            $config->{dns} = $defaults->{dns};
            unshift @{$config->{routing}{rules}}, $defaults->{rule};
            for my $out (@{$config->{outbounds}}) {
                next if $out->{tag} eq 'direct';
                $out->{streamSettings}{sockopt}{domainStrategy} //= 'ForceIPv4v6';
            }
        }
    }
    $config->{inbounds} = \@inbounds;
    $replacement = encode_json($config);
    1;
} or do { print "CONFIG\n"; exit };

if (!eval { rewrite($file, $replacement); 1 }) {
    print eval { rewrite($file, $original); 1 } ? "CONFIG\n" : "ROLLBACK\n";
} elsif (system('/bin/launchctl', 'kickstart', '-k', $target) != 0) {
    print eval { rewrite($file, $original); 1 } ? "RESTART\n" : "ROLLBACK\n";
} else {
    print identity($file), "\n";
}
"""


def change_tun(action, path, expected_id):
    index = checked_config(path, expected_id)
    job = job_path()
    arguments = checked_job(path, job)

    if not any(
        flag in ("-c", "-config", "--config") and value == str(path)
        for flag, value in zip(arguments, arguments[1:])
    ):
        raise PermissionError("Job does not use this Xray config")

    if action == "--tun-on":
        version = query(arguments[0], "version")
        match = (
            re.match(r"Xray (\d+)\.(\d+)\.(\d+)\b", version.stdout)
            if version and not version.returncode
            else None
        )

        if not match or tuple(map(int, match.groups())) < (26, 11, 9):
            raise SystemExit(TUN_VERSION)

    defaults = {"routing": {"rules": []}, "outbounds": []}
    bootstrap_dns(defaults)
    result = authorize(
        shlex.join(
            [
                "/usr/bin/perl",
                "-T",
                "-e",
                EDIT_TUN,
                "--",
                str(path),
                f"system/{job.stem}",
                descriptor_id(index),
                action,
                json.dumps(
                    {
                        "inbound": tun_inbound(),
                        "dns": defaults["dns"],
                        "rule": defaults["routing"]["rules"][0],
                    }
                ),
            ]
        )
    ).strip()
    failure = {
        b"STALE": STALE,
        b"CONFIG": TUN_CONFIG,
        b"RESTART": TUN_RESTART,
        b"ROLLBACK": TUN_ROLLBACK,
    }.get(result)

    if failure:
        raise SystemExit(failure)

    updated = {**index, "identity": config_identity(path)}

    if result != descriptor_id(updated).encode():
        raise SystemExit(TUN_INDEX)

    try:
        write_index(updated)
    except OSError:
        raise SystemExit(TUN_INDEX) from None

    return config_id(updated)


if __name__ == "__main__":
    try:
        action, filename, expected_id = sys.argv[1:]

        if action in ("--tun-on", "--tun-off"):
            print(change_tun(action, Path(filename), expected_id))
        else:
            change_power(action, Path(filename), expected_id)
    except (PermissionError, plistlib.InvalidFileException):
        sys.exit(INVALID_JOB)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired):
        sys.exit(1)
