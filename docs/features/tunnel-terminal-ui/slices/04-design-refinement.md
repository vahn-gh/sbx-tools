---
slice: 04
title: Terminal design refinement
status: draft
spec: ../spec.md
---

# Slice 04: Terminal design refinement

## Goal

Bring the worn metal housing and recessed CRT closer to the [design references](../../design-refs/README.md) without changing the layout or behavior.

## Prerequisite

Before implementation, source and provide two textures suitable for bundling with the app: worn metal for the bezel and subtle glass wear for the CRT. No AI-generated assets.

## Steps

- [ ] Review the supplied textures at panel size and add the approved assets to the macOS app.
- [ ] In [TerminalPanel.swift](../../../../apps/macos/sbx/TerminalPanel.swift), replace the procedural metal scratches with the bezel texture. Adjust shading around the screen recess, screws, lamps, and switch so they look set into the housing.
- [ ] Clip the glass texture to the rounded CRT. Keep it stationary as the content scrolls. Balance reflections, scanlines, and glow so results and selection remain legible.
- [ ] [Format and lint](../spec.md#swift-format) changed Swift files, [build the macOS app](../../../../README.md#optional-run-the-macos-menu-bar-app), and set `status: in-review`.
- [ ] Complete code and visual review against both references.
- [ ] Verify scrolling, row selection, and switch interaction through the new overlays. Check label contrast and lamp visibility in all four connection states.
- [ ] Set `status: implemented`.

## Decisions

- **Layout:** Preserve the CRT width, scrolling heading and counter, and labeled controls on the right bezel.
- **Scope:** Visual changes only. Keep the mock tests and simulated connection behavior unchanged.
