# Initialize the macOS menu bar app

Status: draft

## Goal

Add a minimal native macOS menu bar app to this repository without changing how Linux or macOS users run the existing CLI.

## Behavior

- Build and launch the app locally. It appears in the menu bar, not the Dock.
- The menu identifies the app as `sbx` and offers Quit. It does not show a connection state before CLI integration exists.
- Opening or quitting the app does not run [`sbx`](../../../sbx), prompt for administrator access, or change any proxy settings.

## Design

- Put a standalone SwiftUI app under `apps/macos/`, using `MenuBarExtra`. Proposed minimum: macOS 13, where `MenuBarExtra` was introduced.
- Keep macOS build tooling separate from the [existing CLI setup](../../../README.md#setup). No changes to the Bash or Python code are needed for initialization.
- The future app can use a machine-readable CLI interface instead of parsing Terminal output. The current service commands use `sudo`, so connect/disconnect and their authorization flow are separate work.

## New dependencies

### Runtime dependencies

None beyond macOS system frameworks. The scaffold runs without Homebrew or Xray.

### Dev dependencies

Xcode for building the macOS app only.

## Slices

1. Add the buildable menu bar app scaffold and document how to build and run it locally.

## Out of scope

CLI integration, connection status and controls, subscription settings, privileged service management, distribution, and Windows support.
