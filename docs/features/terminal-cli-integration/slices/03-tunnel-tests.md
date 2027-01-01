---
slice: 03
title: Privileged helper and on-demand tunnel tests
status: implemented
spec: ../spec.md
---

# Slice 03: Privileged helper and on-demand tunnel tests

## Goal

After approving the helper during setup, the user can test all listed tunnels from the CRT without opening Terminal or approving each run. Testing must not switch servers, restart the managed service, or change system routing.

## Steps

- [x] Bundle the repository CLI and its five Python files in `Contents/Resources/CLI/` for setup, status, and tests. Leave standalone installations untouched.
- [x] Add a bundled launch daemon target to the [Xcode project](../../../../apps/macos/sbx.xcodeproj/project.pbxproj). Register it with `SMAppService` from the app during explicit setup, not from the shell script or on panel open.
- [x] Offer **Enable Helper** to existing installations without rerunning setup. Handle pending approval, denial, and revocation without blocking read-only status. Link to System Settings when required.
- [x] [Authenticate XPC peers](../../../../apps/macos/ProbeService.swift) and restrict access to the authorized user. Expose only the tunnel-test operation in this slice. Reject untrusted clients and unsupported requests before accessing protected data.
- [x] Add `sbx ls --core xray --jsonl`. Stream a start event with the total and one flushed result per tunnel from [the existing probe](../../../../xray_probe.py), bypassing [the CLI’s buffered table output](../../../../sbx). Keep normal `sbx ls` unchanged.
- [x] Add **Test All** inside the [CRT](../../../../apps/macos/sbx/TerminalPanel.swift) for a nonempty, current list. Start only on click. Keep row order and the active-server highlight. Show `PENDING`, latency in ms, or `FAILED` beside each name and count successes and failures once in `n/N tunnels tested`.
- [x] [Own the run and results](../../../../apps/macos/sbx/TunnelTests.swift) outside the [transient panel](../../../../apps/macos/sbx/SBXApp.swift). Reopening shows the same run without starting another. Reset results on a new run and discard stale results when the configuration changes.
- [x] Keep completed results on interruption. Distinguish an individual failure from denied authorization or an incomplete stream. Explain how to retry and clean up temporary probe processes on failure or app quit.
- [x] Update the [app instructions](../../../../README.md#optional-run-the-macos-menu-bar-app), lint changed files, and set `status: in-review`.
- [x] Complete code review.
- [x] Run isolated unit tests for helper approval states, rejected requests, and synthetic probe events (out-of-order, failed, duplicate, incomplete, or stale). Do not register a helper or request permissions during development. Follow the [verification limits](../spec.md#review-and-verification): no builds, app launches, desktop automation, or real probes.
- [x] Set `status: implemented`.

## Review notes

- After code approval, all four [Swift checks](../../../../apps/macos/tests/TunnelTests.swift), two [probe stream tests](../../../../tests/test_probe_stream.py), and six [status tests](../../../../tests/test_xray_status.py) passed with synthetic data. Shell syntax, strict Swift lint, project and plist lint, and `git diff --check` passed. No app build, signing, registration, XPC session, or network probes were attempted.
- The app now uses the CLI from the same source tree. This supersedes the separate CLI installation and update steps in slices 01 and 02.
- Final manual verification must cover bundled CLI executability and sibling imports without a standalone install, signature enforcement, System Settings approval and revocation, working directory and file ownership, unprivileged probe execution, and cleanup when quitting mid-run.

## Decisions

- **Streaming:** Match results by exact tunnel name, not arrival order. Use integer milliseconds or `null` for failure. The app requests one pass without retries. Do not apply the [status command’s eight-second timeout](../../../../apps/macos/sbx/TerminalStatus.swift) to a multi-batch run.
- **Protected config:** The [private index](../../../../xray_status.py) contains names only, not probe credentials. The helper may read only the validated managed config. Pass it privately to an unprivileged probe, never through the UI, logs, or a disk copy. Do not run `sbx`, Homebrew, Python, or user-supplied commands as root.
- **Signing:** Both targets inherit the project’s development team. Require an Apple-issued signature with the same team and expected peer identifier. The [helper](../../../../apps/macos/Helper/main.swift) accepts only the active console user who owns `/Applications/sbx.app`. It uses noninteractive system `sudo` only to drop from root to that user before launching the probe.
- **Scope:** Keep power controls and server switching for slice 04.
