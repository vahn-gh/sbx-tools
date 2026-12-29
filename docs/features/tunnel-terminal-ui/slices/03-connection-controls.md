---
slice: 03
title: Simulated connection controls
status: implemented
spec: ../spec.md
---

# Slice 03: Simulated connection controls

## Goal

Use the bezel switch to simulate connecting to a selected mock tunnel. Show each stage on the CRT and the bezel without running the CLI or changing network settings.

## Steps

- [x] Add a physical-style POWER switch and three lamps labeled CONNECTED, CONNECTING, and ERROR to the right bezel in [TerminalPanel.swift](../../../../apps/macos/sbx/TerminalPanel.swift). Animate the switch movement and lamp changes.
- [x] Show the connection state and separate `CORE` and `TUN` values alongside the demo heading. Keep the counter directly below the heading and let all CRT content scroll together.
- [x] Drive the switch, lamps, and text from the same simulated state. Switching off immediately cancels any pending connection and returns to Off.
- [x] [Format and lint](../spec.md#swift-format) changed Swift files, [build the macOS app](../../../../README.md#optional-run-the-macos-menu-bar-app), and set `status: in-review`.
- [x] Complete code review.
- [x] Verify success, failure, switching off mid-connection, and retrying with another tunnel. Confirm test progress and scrolling still work.
- [x] Set `status: implemented`.

## Behavior

| State | CORE | TUN | Lit lamp |
| --- | --- | --- | --- |
| Off (initial) | OFF | OFF | None |
| Connecting | ON | OFF | Yellow |
| Connected | ON | ON | Green |
| Error | OFF | OFF | Red |

- **Selection:** Enable the switch once the selected row has a result, including `FAILED`. Keep it disabled for an empty list, no selection, or a pending result.
- **Outcome:** After one second in Connecting, a latency result leads to Connected and `FAILED` leads to Error. Background test failures alone never light the red lamp.
- **Retry:** While the switch is on, keep the selected tunnel unchanged. Switch off to clear an error or choose another tunnel.
- **Appearance:** Use styled SwiftUI views. Leave texture work for slice 04.
