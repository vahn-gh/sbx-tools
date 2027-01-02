---
slice: 02
title: Mock tunnels and test progress
status: implemented
spec: ../spec.md
---

# Slice 02: Mock tunnels and test progress

## Goal

Let users browse and select mock tunnels in the CRT panel and watch simulated test results arrive without running the CLI.

## Steps

- [x] In [TerminalPanel.swift](../../../../apps/macos/sbx/TerminalPanel.swift), place the progress counter directly below `sbx — DEMO`. Scroll the heading, counter, and rows together. Show enough mock tunnels to exercise the slim green scrollbar.
- [x] Show each tunnel’s name and result: pending, latency in milliseconds, or `FAILED`. Clicking a row highlights it as the sole selection. Keep the selection and row order stable as results arrive.
- [x] Start at `0/N tunnels tested`. Reveal results one at a time, incrementing the counter for successes and failures until it reads `N/N tunnels tested`.
- [x] For an empty list, show `No tunnels` instead of rows, scrollbar, or progress. Skip the simulation.

## Verification

- Swift formatting and lint checks and the macOS app build completed.
- Scrolling, selection during updates, progress after failure and at completion, and the empty mock state were not verified in this slice.

## Decisions

- **Trigger:** Start the simulation automatically each time the panel opens. Cancel it on close. Use fixed in-memory results so each run is repeatable.
- **Selection:** Highlight only. Leave connection changes, the switch, lamps, and `CORE`/`TUN` indicators for slice 03.
