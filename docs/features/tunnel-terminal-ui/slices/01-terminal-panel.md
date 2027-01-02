---
slice: 01
title: Terminal panel and menu bar controls
status: implemented
spec: ../spec.md
---

# Slice 01: Terminal panel and menu bar controls

## Goal

Open a styled terminal from the existing gears icon before adding tunnel data or controls.

## Steps

- [x] Update [SBXApp.swift](../../../../apps/macos/sbx/SBXApp.swift) so a primary click opens the panel below the gears. Keep the `sbx` accessibility label and no Dock icon.
- [x] On right-click or a two-finger secondary click, show only **Open** and **Quit**. Open shows the same panel; Quit exits the app.
- [x] Recess a rounded green CRT into a worn metal bezel, add subtle scanlines, and show `sbx — DEMO` in green monospace text. Leave room on the bezel for the lamps and switch.
- [x] Extract `showContextMenu(for:event:)` from the event handler.

## Verification

- The macOS app built, strict Swift lint passed, and manual checks covered opening the panel, **Open**, and **Quit**.

## Decisions

- **Menu bar:** The prototype started with SwiftUI `MenuBarExtra` on macOS 13+. [Slice 04](04-design-refinement.md) switches to an AppKit status item.
- **Appearance:** Use styled SwiftUI views unless hand-sourced textures are available. No generated assets or new dependencies.
- **Scope:** Keep the screen empty apart from the demo heading. Defer the tunnel data source, list, test feedback, and connection controls to later slices.
