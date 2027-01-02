import Foundation

struct XrayStatus: Decodable {
    enum Indicator: String, Decodable {
        case on, off, unknown

        var label: String { rawValue.uppercased() }

        var tunLabel: String { self == .unknown ? "?" : label }

        var tunExplanation: String {
            switch self {
            case .on: return "Xray has an active system tunnel interface."
            case .off: return "Xray has no active system tunnel interface."
            case .unknown: return "Couldn’t verify Xray’s tunnel interface. It may still be active."
            }
        }
    }

    struct Current: Decodable {
        enum Mode: String, Decodable {
            case manual, automatic, fallback
        }

        let name: String
        let mode: Mode
    }

    let core: Indicator
    let tun: Indicator
    var tunReason: String? = nil
    let tunnels: [String]?
    let configID: String?
    let current: Current?
}

enum TerminalStatus {
    case checking, needsSetup, unavailable
    case ready(XrayStatus)

    var snapshot: XrayStatus? {
        guard case .ready(let snapshot) = self else { return nil }

        return snapshot
    }

    static func load() async -> TerminalStatus {
        let (code, data) = await run(["--status"])

        switch code {
        case 0:
            guard let status = try? JSONDecoder().decode(XrayStatus.self, from: data) else {
                return .unavailable
            }

            return .ready(status)
        case 10:
            return .needsSetup
        default:
            return .unavailable
        }
    }

    static func select(_ name: String, configID: String) async -> Bool {
        let (code, _) = await run(["--select", configID, name])

        return code == 0
    }

    static func changeService(_ action: ConnectionControl.Action) async -> (
        failure: ConnectionControl.Failure?, updatedConfig: String?
    ) {
        let arguments: [String]
        let fallback: ConnectionControl.Failure

        switch action {
        case .start(let id):
            arguments = ["--start", id]
            fallback = .power
        case .stop:
            arguments = ["--stop"]
            fallback = .power
        case .tun(let id, let enabled):
            arguments = [enabled ? "--tun-on" : "--tun-off", id]
            fallback = .tun
        case .select:
            preconditionFailure("Not a service request")
        }

        // Allow time for the native administrator dialog before polling status.
        let (code, output) = await run(arguments, timeout: 125)

        switch code {
        case 0:
            if case .tun = action {
                let id = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .newlines)

                return id.isEmpty ? (.tunIndex, nil) : (nil, id)
            }

            return (nil, nil)
        case -1: return (.cli, nil)
        case 11: return (.cancelled, nil)
        case 12: return (.stale, nil)
        case 13: return (.missingService, nil)
        case 15: return (.invalidService, nil)
        case 16: return (.tunConfig, nil)
        case 17: return (.tunRestart, nil)
        case 18: return (.tunRollback, nil)
        case 19: return (.tunIndex, nil)
        case 20: return (.enableService, nil)
        case 21: return (.disableService, nil)
        case 22: return (.bootstrapService, nil)
        case 23: return (.bootoutService, nil)
        case 24: return (.kickstartService, nil)
        case 25: return (.tunVersion, nil)
        default: return (fallback, nil)
        }
    }

    private static func run(_ arguments: [String], timeout: TimeInterval = 8) async -> (Int32, Data)
    {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: execute(arguments, limit: timeout))
            }
        }
    }

    private static func execute(_ arguments: [String], limit: TimeInterval) -> (Int32, Data) {
        guard let script = Bundle.main.url(forResource: "Setup", withExtension: "command")
        else { return (-1, Data()) }
        let output = Pipe()
        let process = Process()
        process.executableURL = script
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = output

        do {
            try process.run()
        } catch {
            return (-1, Data())
        }

        let timeout = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: timeout)
        // Drain while the CLI runs; a large subscription can fill the pipe before exit.
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        guard process.terminationReason == .exit else { return (-1, Data()) }

        return (process.terminationStatus, data)
    }
}

struct ConnectionControl {
    enum Action {
        case start(String)
        case stop
        case tun(String, Bool)
        case select(String, String)

        var label: String {
            switch self {
            case .start: return "Starting…"
            case .stop: return "Stopping…"
            case .tun(_, let enabled): return enabled ? "Enabling TUN…" : "Disabling TUN…"
            case .select: return "Switching…"
            }
        }

        var operation: String {
            switch self {
            case .start: return "Start Xray"
            case .stop: return "Stop Xray"
            case .tun(_, let enabled): return enabled ? "Enable TUN" : "Disable TUN"
            case .select: return "Select tunnel"
            }
        }
    }

    enum Failure: String {
        case cancelled = "Authorization cancelled"
        case missingService = "Xray service not installed"
        case stale = "Config changed — refresh"
        case power = "Authorization or launchctl failed"
        case cli = "Bundled CLI unavailable or timed out"
        case invalidService = "Unexpected Xray service definition"
        case tun = "TUN authorization or command failed"
        case tunConfig = "Couldn’t update Xray’s TUN config"
        case tunRestart = "Xray restart failed; config restored"
        case tunRollback = "Couldn’t restore Xray config"
        case tunIndex = "TUN config changed — refresh list"
        case tunVersion = "TUN needs Xray 26.11.9 or later"
        case enableService = "launchctl enable failed"
        case disableService = "launchctl disable failed"
        case bootstrapService = "launchctl bootstrap failed"
        case bootoutService = "launchctl bootout failed"
        case kickstartService = "launchctl kickstart failed"
        case selection = "Switch failed — retry row"
        case timeout = "Unconfirmed — refresh"
    }

    enum Step: Equatable {
        case wait, done, stale
        case switchTo(String, String)
    }

    private(set) var next: String?
    private var nextConfig: String?
    private(set) var action: Action?
    private(set) var failure: Failure?

    var hasError: Bool { failure != nil && failure != .cancelled }

    func canPower(_ snapshot: XrayStatus, testing: Bool) -> Bool {
        guard action == nil, !testing else { return false }

        return snapshot.core == .on
            || (snapshot.core == .off && snapshot.configID != nil
                && snapshot.tunnels?.isEmpty == false)
    }

    mutating func choose(_ name: String, in snapshot: XrayStatus, testing: Bool) {
        guard action == nil, !testing, let id = snapshot.configID,
            snapshot.tunnels?.contains(name) == true, snapshot.core != .unknown
        else { return }
        failure = nil

        if snapshot.core == .off {
            next = next == name ? nil : name
            nextConfig = id
        } else {
            action = .select(id, name)
        }
    }

    mutating func beginPower(_ snapshot: XrayStatus, testing: Bool) {
        guard canPower(snapshot, testing: testing) else { return }
        failure = nil

        if snapshot.core == .on {
            action = .stop
        } else if let id = snapshot.configID {
            action = .start(id)
        }
    }

    func canToggleTUN(_ snapshot: XrayStatus) -> Bool {
        action == nil && snapshot.core == .on && snapshot.tun != .unknown
            && snapshot.configID != nil
    }

    mutating func beginTUN(_ snapshot: XrayStatus) {
        guard canToggleTUN(snapshot), let id = snapshot.configID else { return }
        failure = nil
        action = .tun(id, snapshot.tun == .off)
    }

    mutating func observe(_ snapshot: XrayStatus) {
        if nextConfig != snapshot.configID || snapshot.core == .on && action == nil {
            next = nil
            nextConfig = nil
        }
    }

    mutating func step(
        after snapshot: XrayStatus?, expired: Bool, updatedConfig: String? = nil
    ) -> Step {
        guard let snapshot, let action else { return .wait }

        switch action {
        case .stop:
            return snapshot.core == .off ? .done : .wait
        case .start(let id):
            guard snapshot.configID == id else { return .stale }
            guard snapshot.core == .on, snapshot.current != nil else { return .wait }
            guard let next, nextConfig == id else { return .done }
            guard !expired else { return .wait }
            self.action = .select(id, next)

            return .switchTo(id, next)
        case .tun(_, let enabled):
            guard snapshot.configID == updatedConfig else { return .stale }

            return snapshot.core == .on && snapshot.tun == (enabled ? .on : .off) ? .done : .wait
        case .select(let id, let name):
            guard snapshot.configID == id else { return .stale }

            return snapshot.core == .on && snapshot.current?.mode == .manual
                && snapshot.current?.name == name ? .done : .wait
        }
    }

    mutating func finish(_ failure: Failure?, snapshot: XrayStatus?) {
        action = nil
        self.failure = failure

        if let snapshot {
            observe(snapshot)
        }
    }
}
