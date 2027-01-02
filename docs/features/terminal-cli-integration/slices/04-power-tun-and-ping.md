---
slice: 04
title: Power, TUN controls, and ping results
status: in-review
spec: ../spec.md
---

# Slice 04: Power, TUN controls, and ping results

## Goal

Fix power and TUN behavior found in QA and refine the ping controls.

## Steps

- [x] Fix [service and TUN detection](../../../../xray_status.py). Homebrew installed Xray under `sh.brew.xray`, but the app only checked `homebrew.mxcl.xray`. Use the installed job label for status and power, and check macOS kernel control socket ownership by that job’s PID instead of using unprivileged `lsof` on root Xray.
- [x] Use underlined **Sort ↓** (lowest ping first, failures last) and **Sort ↑** (failures first, then highest ping first). No third sort state or border; keep subscription order until measurements exist.
- [x] Remove the CRT’s `CORE` readout. Put a single underlined **Test** action at the top right, including after a run. Show progress in the list while testing and hide the count on completion.
- [x] Scroll to the top when a test starts. Reduce the list’s horizontal inset and the CRT’s vertical padding.
- [x] Save power changes, TUN detection, and TUN switching in `~/Library/Logs/sbx.log`. Record which operation failed and why, without logging configuration contents or credentials.
- [x] Remove the **CONNECTING** lamp. Arrange the lamps from top to bottom: **TUN**, **CONNECTED**, **ERROR**. Keep **TUN** steadily lit while TUN is active and unlit otherwise. Do not blink it during connection changes.
- [x] Let users click the CRT’s TUN indicator to switch modes with macOS administrator authorization. Update the installed config and restart the same Xray job; confirm the new TUN state separately from core power.
- [x] Keep the window open through focus changes and authorization prompts. Dismiss it only on an explicit close.
- [x] Check the TUN-off QA report against the file log and keep the **ERROR** lamp off when authorization is cancelled.
- [x] Lint changed Swift files and set `status: in-review`.
- [ ] Wait for code review.
- [x] Unit-test both ping sort directions with multiple failed tunnels using synthetic results.
- [ ] Wait for QA results.
- [ ] Set `status: implemented`.

## Verification

- Strict Swift lint, Swift type-checking (with existing macOS 14 deprecation warnings), shell/Python/Perl syntax checks, and 20 targeted Python tests passed.
- Read-only local status found the running Xray job and its own TUN socket. Synthetic proxy-only status ignored unrelated VPN sockets. Synthetic config edits exercised TUN on, off, and rollback without touching the service.
- QA logs confirm TUN off and on and power stop and start were verified. They also show separate cancelled authorizations; no failure was logged for the completed TUN-off request.
- Follow-up: Swift lint and type-checking passed. Eleven Swift checks passed, including both sort directions with multiple failures and a regression check that cancellation does not light **ERROR**. Live panel and authorization behavior still need QA.

## Decisions

- **TUN status:** Use socket ownership, not core power or another VPN’s interface. Report unknown when macOS does not provide enough information.
- **TUN switch:** Keep the existing per-action macOS authorization workflow. Restarting Xray resets manual server selection. Turning TUN off removes its inbound but preserves DNS settings and the local proxies.
