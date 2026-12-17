"""Console diagnostics for the sbx Python scripts. Stdout stays machine-readable."""

import os
import sys


COLORS = {"info": "36", "success": "32", "warning": "33", "error": "31"}


def log(tool, message, level="info"):
    mode = os.environ.get("SBX_COLOR", "auto")
    enabled = not os.environ.get("NO_COLOR") and (
        mode == "always" or (mode != "never" and sys.stderr.isatty() and os.environ.get("TERM") != "dumb")
    )
    label = f"[{tool}]"
    if enabled:
        label = f"\033[1;{COLORS[level]}m{label}\033[0m"
    print(f"{label} {message}", file=sys.stderr, flush=True)
