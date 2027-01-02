---
slice: 01
title: First-time setup from the CRT screen
status: implemented
spec: ../spec.md
---

# Slice 01: First-time setup from the CRT screen

## Goal

Let a new user click **Set Up** inside the CRT and finish installation and configuration in Terminal.app without typing commands.

## Steps

- [x] On each [panel open](../../../../apps/macos/sbx/SBXApp.swift), check for the CLI, its prerequisites, and completed configuration without prompting for permissions. A stopped service is not missing setup.
- [x] When setup is incomplete, replace the list and test progress in [TerminalPanel.swift](../../../../apps/macos/sbx/TerminalPanel.swift) with a short prompt and **Set Up** inside the green screen. Keep the lamps dark and power disabled. Show a retryable error if Terminal.app cannot open the script.
- [x] Bundle the executable [Setup.command](../../../../apps/macos/sbx/Setup.command) in the [app target](../../../../apps/macos/sbx.xcodeproj/project.pbxproj). Open it explicitly in Terminal.app so setup continues when the panel closes.
- [x] Check [macOS prerequisites](../../../../README.md#macos), explain missing components, and ask before installing Homebrew, required tools, or `sbx` with its sibling Python files. Reuse working installations on retry.
- [x] For an unconfigured installation, prompt privately for a subscription URL or file and confirm the routing choices. Explain config replacement, service restart, and startup at boot before calling [`sbx start`](../../../../sbx). Back up any existing config privately before replacement. Leave administrator prompts to Terminal.app.
- [x] Verify the initial selection with `sbx now` before recording success. On cancellation or failure, explain the next step and allow retry without repeating completed installs. Update the [app instructions](../../../../README.md#optional-run-the-macos-menu-bar-app).

## Verification

- Passed Bash syntax, strict Swift lint, Debug build, and executable resource checks.
- Isolated setup checks covered fresh and existing installations, declined prompts, partial failures, retries, private backups, subscription input, and selection verification. The CLI and generator also ran against a synthetic local subscription.
- In a simulated setup, Terminal.app continued after panel dismissal, cancellation allowed retry, and reopening showed completion even with the service stopped. The panel offered a retry when Terminal.app was unavailable.
- Real installation, administrator authorization, and routing were not verified in this slice.

## Decisions

- **CLI location (superseded):** [Slice 03](03-tunnel-tests.md) replaces the separate CLI installation with an app-bundled copy. Do not modify shell profiles or overwrite unrelated files.
- **Readiness:** Store only a nonsecret completion marker for script-driven setup. Check that the CLI, prerequisites, and config still exist on reopen. For an existing installation without a marker, let the script verify and reuse its managed config rather than assuming any Homebrew config belongs to `sbx`.
- **Scope:** Show “Setup complete” instead of mock tunnels after setup. Live status and tunnel listing belong to slice 02; this slice does not enable the power button.
