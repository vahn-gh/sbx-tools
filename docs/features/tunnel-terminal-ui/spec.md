# Tunnel terminal UI

Status: implemented

## Goal

Build an interactive prototype of the `sbx` menu bar terminal so we can review its appearance and behavior before connecting it to the CLI.

## Behavior

- Click the interlocking gears to open the terminal. Right-click or use a two-finger click for **Open** and **Quit**.
- Scroll through mock tunnels, inspect latency or failure results, and select a row. Show an empty state when there are no tunnels.
- Show `CORE` and `TUN` as separate on/off indicators. Pressing the power button changes only the simulated state. Clearly label the display as a demo.
- During a simulated test, update `n/nn tunnels tested` as each result arrives, including failures.

## Design

- Use an [AppKit status item and transparent borderless panel](../../../apps/macos/sbx/SBXApp.swift) to host the SwiftUI terminal on macOS 13+. Keep mock data and interaction state in memory.
- Recess a rounded green CRT into worn metal. Use green monospace text, subtle scanlines, and a slim green scrollbar. Place three labeled lamps and a circular power button on the right bezel. Use styled views and a hand-sourced metal texture.
- Lamp meanings: green for connected, yellow for connecting, red for an error, all dark when off. Keep the state readable without relying on color alone.

## New dependencies

### Runtime dependencies

None.

### Dev dependencies

No separate installation is needed. Use the `swift-format` bundled with Xcode.

## Swift formatting

Before submitting each slice for review, format and lint only the Swift files changed in that slice. Run these commands from the repository root, replacing `<files>` with the file paths:

```sh
xcrun swift-format format --in-place <files>
xcrun swift-format lint --strict <files>
```

## Slices

1. [Open the styled metal and CRT panel from the menu bar and offer Open and Quit on right-click.](slices/01-terminal-panel.md)
2. [Add the scrollable mock tunnel list, row selection, empty state, and simulated test progress with latency and failure results.](slices/02-mock-tunnels.md)
3. [Wire the power button, `CORE` and `TUN` indicators, and status lamps to animated, simulated connection changes.](slices/03-connection-controls.md)
4. [Refine the metal housing, lamps, and power button.](slices/04-design-refinement.md)

## Out of scope

CLI integration or changes, real tunnel tests, proxy or network changes, subscription settings, and releases.
