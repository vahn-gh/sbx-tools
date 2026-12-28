# 01 — Menu bar scaffold

status: implemented

## Goal

Build and run a native `sbx` menu bar app from the same repo without touching the CLI or proxy service. See the [feature spec](../spec.md).

## Scope and assumptions

- Use a standalone Xcode project in `apps/macos/`, targeting macOS 13 or later. No third-party dependencies or Apple developer account are needed for a local build.
- Use SwiftUI `MenuBarExtra` with the built-in `gearshape.2` SF Symbol (interlocking gears) and an `sbx` accessibility label. Set `LSUIElement` so the app has no Dock icon. The menu shows `sbx` and a Quit action.
- No CLI subprocesses, connection status, authorization prompts, or network and service changes.

## Steps

- [x] Add the [Xcode project](../../../../apps/macos/sbx.xcodeproj) and minimal [SwiftUI app](../../../../apps/macos/sbx/SBXApp.swift).
- [x] Document [how to build and run it locally from Xcode](../../../../README.md#optional-run-the-macos-menu-bar-app) without changing CLI setup.
- [x] Build the app with `xcodebuild`, placing build output under `.tmp/`.
- [x] Complete code review.
- [x] After review, verify that the interlocking gears appear in the menu bar, no Dock icon appears, and Quit removes the menu bar icon.
