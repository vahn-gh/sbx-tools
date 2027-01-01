# Terminal CLI integration

Status: in progress

## Goal

Let users start first-time setup from the macOS menu bar app without typing commands. Connect the terminal panel to `sbx` for real tunnels, test results, and service controls.

## Behavior

- When setup is incomplete, show the **Set Up** button inside the green CRT screen in place of the tunnel list. Keep the power button and lamps on the bezel. Clicking it opens Terminal.app and starts an interactive script that explains the changes, asks for required inputs, and requests administrator permission when needed. Users never need to type a command.
- The script checks for `sbx` and its [macOS prerequisites](../../../README.md#macos), explains what is missing, and installs only the missing components with user approval. On retry, skip components already installed.
- Recheck setup when the panel reopens. Show the real connection and tunnels once configured. If setup failed or was canceled, let the user retry.
- Run a real tunnel test on demand. Show completed results as they arrive, count failures as completed, and distinguish a failed tunnel from a test that could not run. Testing does not change the selected server.
- Select a tunnel for the next connection or switch to it while connected. The power button starts the service from its installed configuration or stops it. Show when administrator authorization is required and report failures without claiming success.
- Keep `CORE` and `TUN` separate: a running core is not proof that TUN is active. Show unknown state when it cannot be verified. Closing or reopening the panel does not disconnect the service or reset an in-progress operation.

## Design

- Preserve the [terminal UI](../../../apps/macos/sbx/TerminalPanel.swift) and keep operation state outside the [transient panel](../../../apps/macos/sbx/SBXApp.swift). Only the setup script runs interactively in Terminal.app. Run routine CLI commands asynchronously with explicit arguments, without a shell or dependence on a login shell's `PATH`.
- Extend [`sbx`](../../../sbx) with a small machine-readable interface for status, tunnel listing, and streamed test results from the [existing probe](../../../xray_probe.py). Preserve existing human-facing output. Keep config contents and credentials out of app-facing output and logs.
- Add a CLI command to start the installed config without replacing it. The current `sbx start` requires a subscription and rewrites the config. Reuse existing service and selection logic instead of implementing another proxy controller in the app.
- **Assumption for review:** Target macOS with Homebrew-managed Xray. Use a macOS administrator prompt for routine service controls when needed. Do not rely on interactive `sudo` in a GUI subprocess or require passwordless sudo.
- The app ships with the setup script, not the `sbx` CLI. The script installs `sbx` together with the companion files it needs.

## New dependencies

### Runtime dependencies

`sbx` and its [documented macOS prerequisites](../../../README.md#macos). No additional third-party dependency planned.

### Dev dependencies

None. Use Xcode's bundled `swift-format` for changed Swift files.

## Review and verification

- For the remaining slices, pause for code review. Limit verification to linting and isolated unit tests with synthetic data. Do not build or launch apps, run setup, query the live proxy, probe tunnels, or change services or routing.
- Defer functional, UI, integration, and end-to-end checks to the final slice. Prepare a checklist then; wait for separate approval before running anything beyond lint and unit tests. Include setup and retry, panel reopen and status, probe progress, and connection controls.
- Do not control the mouse or keyboard, automate the desktop, take screenshots, or record the screen at any stage.

## Slices

1. [Add the Set Up button and interactive Terminal.app script to install `sbx` and missing dependencies, configure `sbx`, and support retries.](slices/01-first-time-setup.md)
2. [Add machine-readable Xray service status and tunnel listing to `sbx`; show them in the panel instead of mock data.](slices/02-status-and-tunnels.md)
3. Stream real probe results to the panel and replace simulated test progress.
4. Wire up authorized start/stop and server selection; refresh the indicators from observed state.

## Out of scope

A native subscription editor, subscription refresh, sing-box GUI support, and visual redesign.
