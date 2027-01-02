---
slice: 04
title: Power, TUN controls, and ping results
status: draft
spec: ../spec.md
---

# Slice 04: Power, TUN controls, and ping results

## Goal

Fix QA results

## Steps

- [ ] Investigate why the panel always shows `TUN ?`. Trace [TUN detection](../../../../xray_status.py) in both TUN and proxy-only modes to determine whether the unknown state is expected or indicates a bug.
- [ ] Fix [ping sorting](../../../../apps/macos/sbx/ProbeProgress.swift) to match Throne. **Ping ↑** lists the lowest ping first and all `FAILED` rows at the bottom. **Ping ↓** puts all `FAILED` rows at the top, then lists pings from highest to lowest. Never mix failures between measured pings.
- [ ] Move the `n/N tunnels tested` count and **Test**/**Retest** buttons into the [tunnel list’s scroll view](../../../../apps/macos/sbx/TerminalPanel.swift) so they scroll with the rows.
- [ ] Remove the `sbx` title and the border around **Ping**. Leave just **Ping** and the sort arrow.
- [ ] Reduce the inner padding of **Test** and **Retest** without changing other buttons.
- [ ] Log power changes, TUN detection, and TUN switching to the macOS unified log using `sbx` as the subsystem so users can filter by `sbx` in Console.app. Record which operation failed and why, without logging configuration contents or credentials.
- [ ] Remove the **CONNECTING** lamp. Arrange the lamps from top to bottom: **TUN**, **CONNECTED**, **ERROR**. Keep **TUN** steadily lit while TUN is active and unlit otherwise. Do not blink it during connection changes.
- [ ] Find a way to turn TUN on and off from the panel. Restarting Xray is acceptable if needed.
- [ ] Lint changed Swift files, check changed scripts, and set `status: in-review`.
- [ ] Wait for code review.
- [ ] Unit-test both ping sort directions with multiple failed tunnels using synthetic results.
- [ ] Wait for QA results.
- [ ] Set `status: implemented`.

## Decisions

- **Scope:** Keep verification in this slice..
- **TUN status:** Use Xray’s actual tunnel state, not the core’s power state or another VPN’s interface.
