# Tunnel terminal UI

Status: draft

## Goal

Build an interactive prototype of the `sbx` menu bar terminal so we can review its appearance and behavior before connecting it to the CLI.

## Behavior

- Click the interlocking gears to open the terminal. Quit and "Open" is available when pressing right click or two fingers on touchpad
- Scroll through mock tunnels, inspect latency or failure results, and select a row. Show an empty state when there are no tunnels.
- Show `CORE` and `TUN` as separate on/off indicators. Flipping the switch changes only the simulated state. Clearly label the display as a demo.
- During a simulated test, update `n/nn tunnels tested` as each result arrives, including failures.

## Design

- Use the window style of the existing [SwiftUI `MenuBarExtra`](../../../apps/macos/sbx/SBXApp.swift) on macOS 13+. Keep mock data and interaction state in memory.
- Follow the [screen and housing references](../design-refs/README.md): a rounded green CRT recessed into worn metal, green monospace text, subtle scanlines, and a slim green scrollbar. Place three lamps and a physical-style switch on the bezel. Use styled views or hand-sourced textures, not AI-generated assets. If hand-sourced textures are unavailable use styled views until provided with textures.
- Proposed lamp meanings: green for connected, yellow for connecting, red for an error, all dark when off. Keep the state readable without relying on color alone.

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
3. [Wire the physical switch, `CORE` and `TUN` indicators, and status lamps to animated, simulated connection changes.](slices/03-connection-controls.md)
4. [Refine the terminal design against the screen and housing references.](slices/04-design-refinement.md) Implementation requires hand-sourced textures for the worn metal bezel and CRT glass.

## Out of scope

CLI integration or changes, real tunnel tests, proxy or network changes, subscription settings, and releases.
