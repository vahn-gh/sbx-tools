---
slice: 02
title: Xray status and tunnel list
status: implemented
spec: ../spec.md
---

# Slice 02: Xray status and tunnel list

## Goal

Replace “Setup complete” with a read-only view of the configured tunnels, current selection, and separate `CORE` and `TUN` indicators. Opening the panel must not prompt for a password, test tunnels, or change routing.

## Steps

- [x] Add `sbx status --json --core xray` to [the CLI](../../../../sbx). Use [xray_status.py](../../../../xray_status.py) to return one JSON object with core and TUN state, configured tunnel names in config order (excluding `direct`), and the current server and selection mode (manual, automatic, or fallback) when known. Preserve existing CLI output.
- [x] Make tunnel names available even while Xray is stopped. Handle root-only configs and older CLI installations through [Setup.command](../../../../apps/macos/sbx/Setup.command) without replacing an existing config or starting a stopped service just to refresh the list.
- [x] On each [panel open](../../../../apps/macos/sbx/SBXApp.swift), resolve the same CLI as setup and [fetch status asynchronously](../../../../apps/macos/sbx/TerminalStatus.swift) with a timeout. Keep **Set Up** for incomplete installations. Distinguish an unavailable list or incompatible CLI from an empty list and offer a retry or update action.
- [x] Restore the scrollable green list in [TerminalPanel.swift](../../../../apps/macos/sbx/TerminalPanel.swift), mark the current server, and show `ON`, `OFF`, or `?` for each indicator. Leave the lamps and power button inactive. Update the [app instructions](../../../../README.md#optional-run-the-macos-menu-bar-app).
- [x] Check shell syntax, strictly lint changed Swift files, and set `status: in-review`.
- [x] Complete code review.
- [x] Run isolated unit tests with synthetic inputs for status mapping, selection modes, stale or empty lists, incompatible output, and credential exclusion. Defer panel and CLI integration checks per the [verification rules](../spec.md#review-and-verification).
- [x] Set `status: implemented`.

## Review notes

- Passed shell and Python syntax checks, project file lint, strict Swift lint, and all six [isolated status tests](../../../../tests/test_xray_status.py).
- The pinned installer still needs a published revision with `status` before release. During development, setup can use a compatible checkout linked at `~/.local/bin/sbx`. No app launch, build, or live proxy checks were performed.

## Decisions

- **Protected config:** [`sbx start`](../../../../sbx) installs a root-owned `0600` config. During authorized setup, save only the tunnel names, fallback tag, and config file identity in a private per-user index. Reject stale data after config changes and offer an explicit refresh through Terminal. Never copy the full config into the app or weaken its permissions.
- **Status:** Use local service and API evidence. An API failure alone does not mean `CORE OFF`. A configured TUN inbound alone does not mean `TUN ON`; require runtime evidence tied to Xray or show `?`. Never infer connectivity from the setup marker.
- **CLI compatibility:** Slice 01 pins a revision without `status`. Pin a compatible published revision before shipping. Do not silently overwrite a user-managed CLI.
- **Scope:** No latency tests, server switching, start/stop, or background polling. Defer those controls to slices 03–04.
