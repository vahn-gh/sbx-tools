# Initialize the macOS menu bar app

Status: implemented

## Goal

Provide a native `sbx` menu bar app that developers can build and run locally without setting up the CLI or a proxy service.

## Behavior

- Launching the app shows interlocking gears in the menu bar and no Dock icon.
- The menu bar item has the accessibility label `sbx`. Clicking it shows the app name and **Quit**.
- Quitting removes the menu bar item. Neither launch nor quit runs the CLI, requests administrator access, or changes proxy settings.

## Design

- The standalone [Xcode project](../../../apps/macos/sbx.xcodeproj) targets macOS 13 or later and sets `LSUIElement` to keep the app out of the Dock.
- The [SwiftUI app](../../../apps/macos/sbx/SBXApp.swift) uses `MenuBarExtra` with the built-in `gearshape.2` symbol.

## New dependencies

### Runtime dependencies

None beyond macOS system frameworks.

### Dev dependencies

Xcode for local builds. No Apple developer account is required.

## Slices

1. [Add the buildable menu bar app scaffold and document how to build and run it locally.](slices/01-menu-bar-scaffold.md)

## Out of scope

The tunnel terminal interface, CLI integration, proxy controls, and releases.
