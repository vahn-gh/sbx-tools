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
- [x] Check script syntax, format and strictly lint changed Swift files, build the app, and set `status: in-review`.
- [x] Complete code review.
- [x] Verify fresh setup, existing setup, cancellation, partial failure, retry, and panel reopen with isolated fixtures.
- [x] Set `status: implemented`.

## Verification

- Passed Bash syntax, strict Swift lint, Debug build, and executable resource checks.
- Ran setup in a network-denied sandbox with fake installers, privileges, and Xray. Checked declined prompts, failed installs, retry, private backups, subscription input, and selection verification. Also exercised the repository CLI and generator with a synthetic local subscription and Homebrew Bash.
- In a separate QA build, triggered the menu click handler and pressed **Set Up** through Accessibility. Verified Terminal.app continued after panel dismissal, cancellation allowed retry, and reopening showed completion even with the simulated service stopped. Simulated missing Terminal.app and verified the retry prompt.
- Deferred real installation, administrator authorization, and routing checks until the feature is complete.

## Decisions

- **CLI location:** Reuse a working `sbx` in `~/.local/bin` or standard Homebrew paths. Otherwise install a pinned revision from [sbx-tools](https://github.com/vahn-gh/sbx-tools) under `~/Library/Application Support/sbx/`. Do not modify shell profiles or overwrite unrelated files.
- **Readiness:** Store only a nonsecret completion marker for script-driven setup. Check that the CLI, prerequisites, and config still exist on reopen. For an existing installation without a marker, let the script verify and reuse its managed config rather than assuming any Homebrew config belongs to `sbx`.
- **Scope:** Show “Setup complete” instead of mock tunnels after setup. Live status and tunnel listing belong to slice 02; this slice does not enable the power button.
