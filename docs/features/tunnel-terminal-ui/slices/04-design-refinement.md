---
slice: 04
title: Terminal design refinement
status: implemented
spec: ../spec.md
---

# Slice 04: Terminal design refinement

## Goal

Refine the metal housing, lamps, and power button while preserving the green CRT, scrolling content, and simulated connection behavior.

## Steps

- [x] In [TerminalPanel.swift](../../../../apps/macos/sbx/TerminalPanel.swift), blend the [metal texture](../../../../apps/macos/sbx/top-view-surface-made-metal.jpg) at 60% opacity over a lighter gray gradient. Remove the screws and align the recessed bezel corners.
- [x] Replace `MenuBarExtra` with an [AppKit status item and transparent borderless panel](../../../../apps/macos/sbx/SBXApp.swift) so the housing defines the window shape. Keep primary click, **Open**, **Quit**, and outside-click dismissal.
- [x] Add glass-style lamps with textured sockets and faded labels underneath. Use a round red power button with a brighter symbol when on.
- [x] Format and lint the changed Swift files, build the macOS app, and complete design review.

## Decisions

- Keep the existing CRT scanlines and glow without adding a glass texture.
- Draw the lamps and button in SwiftUI. Bundle only the resized metal texture.
