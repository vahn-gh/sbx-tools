import Combine
import Darwin
import Foundation

@MainActor
final class TerminalSession: ObservableObject {
    private var probe: Process?
    private var refreshID = 0
    @Published private(set) var progress: ProbeProgress?
    @Published private(set) var status = TerminalStatus.checking
    @Published private(set) var control = ConnectionControl()
    @Published var pingOrder = PingOrder.original

    var busy: Bool { control.action != nil || progress?.phase.active == true }

    var powerBlocker: String? {
        switch status {
        case .checking: return "Checking Xray status…"
        case .needsSetup: return "Complete setup to use Power."
        case .unavailable: return "Retry the status check before using Power."
        case .ready(let snapshot):
            if let action = control.action {
                return action.label
            }

            if progress?.phase.active == true {
                return "Wait for tunnel tests to finish."
            }

            if snapshot.core == .unknown {
                return "Refresh to confirm whether Xray is running."
            }

            if !control.canPower(snapshot, testing: false) {
                return "Power needs an up-to-date, nonempty tunnel list."
            }

            return nil
        }
    }

    func dismissFailure() {
        control.finish(nil, snapshot: status.snapshot)
    }

    func refresh(dismissFailure: Bool = false) async {
        guard control.action == nil else { return }

        if dismissFailure {
            self.dismissFailure()
        }

        refreshID += 1
        let request = refreshID
        status = .checking
        let updated = await TerminalStatus.load()
        guard request == refreshID, control.action == nil else { return }
        apply(updated)
    }

    private func apply(_ updated: TerminalStatus) {
        if let snapshot = updated.snapshot {
            control.observe(snapshot)

            if let progress, progress.configID != snapshot.configID || progress.phase == .stale {
                cancelProbe()
                self.progress = nil
                pingOrder = .original
            }
        }

        status = updated
    }

    func choose(_ name: String) {
        guard control.action == nil, let snapshot = status.snapshot else { return }
        control.choose(name, in: snapshot, testing: progress?.phase.active == true)
        guard case .select(let id, let target) = control.action else { return }

        Task {
            let selected = await TerminalStatus.select(target, configID: id)
            await verify(selected ? nil : .selection)
        }
    }

    func togglePower() {
        guard !busy, let snapshot = status.snapshot else { return }
        control.beginPower(snapshot, testing: false)
        guard let action = control.action else { return }

        Task {
            let failure = await TerminalStatus.changePower(action)
            await verify(failure)
        }
    }

    // Only poll during a user action. A successful command is not evidence of a state change.
    private func verify(_ commandFailure: ConnectionControl.Failure?) async {
        var failure = commandFailure
        let deadline = ContinuousClock.now + .seconds(12)

        while true {
            let updated = await TerminalStatus.load()
            apply(updated)
            let snapshot = updated.snapshot

            if let failure {
                control.finish(failure, snapshot: snapshot)

                return
            }

            let expired = ContinuousClock.now >= deadline

            switch control.step(after: snapshot, expired: expired) {
            case .done:
                control.finish(nil, snapshot: snapshot)
            case .stale:
                control.finish(.stale, snapshot: snapshot)
            case .switchTo(let id, let name):
                if !(await TerminalStatus.select(name, configID: id)) {
                    failure = .selection
                }

                continue
            case .wait:
                if !expired {
                    try? await Task.sleep(for: .milliseconds(500))
                    continue
                }

                control.finish(.timeout, snapshot: snapshot)
            }

            return
        }
    }

    func testTunnels(names: [String], filters: ProbeFilters) {
        guard !busy, !names.isEmpty, let configID = status.snapshot?.configID,
            let script = Bundle.main.url(forResource: "Setup", withExtension: "command")
        else { return }
        progress = ProbeProgress(configID: configID, names: Set(names), filters: filters)

        let worker = Process()
        let input = Pipe()
        let output = Pipe()
        worker.executableURL = script
        worker.arguments = ["--probe", configID]
        worker.standardInput = input
        worker.standardOutput = output
        worker.standardError = FileHandle.nullDevice

        do {
            try worker.run()
        } catch {
            progress?.phase = .interrupted

            return
        }

        probe = worker
        // Keep subscription names out of argv and never block the panel on a full pipe.
        let writer = input.fileHandleForWriting
        Task.detached {
            defer { try? writer.close() }
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? writer.write(contentsOf: JSONEncoder().encode(names))
        }
        Task { await consume(output.fileHandleForReading, from: worker) }
    }

    private func consume(_ output: FileHandle, from worker: Process) async {
        defer { try? output.close() }

        do {
            for try await line in output.bytes.lines {
                guard probe === worker else { return }
                progress?.receive(line)

                if progress?.phase.active != true {
                    break
                }
            }
        } catch {
            guard probe === worker else { return }
            progress?.phase = .interrupted
        }

        guard probe === worker else { return }

        if progress?.phase.active == true {
            // EOF before a start event can mean the user cancelled the password dialog.
            let code = await Task.detached {
                worker.waitUntilExit()

                return worker.terminationStatus
            }.value
            guard probe === worker else { return }
            progress?.finish(exitCode: code)
        }

        if progress?.phase == .complete {
            probe = nil
        } else {
            cancelProbe()
        }

        if progress?.phase == .complete || progress?.phase == .interrupted {
            await refresh()
        }
    }

    func cancelProbe() {
        if let probe, probe.isRunning {
            probe.terminate()
        }

        probe = nil
    }
}
