---
slice: 01
title: Terminal panel and menu bar controls
status: implemented
spec: ../spec.md
---

# Slice 01: Terminal panel and menu bar controls

## Goal

Open a styled terminal from the existing gears icon so we can review the panel’s appearance and menu bar interactions before adding tunnel data or controls.

## Steps

- [x] Update [SBXApp.swift](../../../../apps/macos/sbx/SBXApp.swift) so a primary click opens the panel below the gears. Keep the `sbx` accessibility label and no Dock icon.
- [x] On right-click or a two-finger secondary click, show only **Open** and **Quit**. Open shows the same panel; Quit exits the app.
- [x] Match the [design references](../../design-refs/README.md): recess a rounded green CRT into a worn metal bezel, add subtle scanlines, and show `sbx — DEMO` in green monospace text. Leave room on the bezel for the lamps and switch.
- [x] Build the [macOS app](../../../../README.md#optional-run-the-macos-menu-bar-app) and set `status: in-review`.
- [x] Complete code review and extract `showContextMenu(for:event:)` from the event handler.
- [x] Confirm the panel works in manual review, including **Open** and **Quit**.
- [x] Format both Swift files with [four-space indentation](../../../../apps/macos/.swift-format), run strict lint, and rebuild the macOS app.
- [x] Set `status: implemented`.

## Decisions

- **Menu bar:** Start with SwiftUI `MenuBarExtra` in window style on macOS 13+. Verify secondary-click handling on the icon itself. If it requires replacing `MenuBarExtra` with an AppKit status item, confirm that change before proceeding.
- **Appearance:** Use styled SwiftUI views unless hand-sourced textures are available. No generated assets or new dependencies.
- **Scope:** Keep the screen empty apart from the demo heading. Defer the tunnel data source, list, test feedback, and connection controls to later slices.
