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

    static func changePower(_ action: ConnectionControl.Action) async -> ConnectionControl.Failure?
    {
        let arguments: [String]

        switch action {
        case .start(let id): arguments = ["--start", id]
        case .stop: arguments = ["--stop"]
        case .select: preconditionFailure("Not a power request")
        }

        // Allow time for the native administrator dialog before polling status.
        let (code, _) = await run(arguments, timeout: 125)

        switch code {
        case 0: return nil
        case 11: return .cancelled
        case 12: return .stale
        case 13: return .missingService
        default: return .power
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
        case select(String, String)

        var label: String {
            switch self {
            case .start: return "Starting…"
            case .stop: return "Stopping…"
            case .select: return "Switching…"
            }
        }
    }

    enum Failure: String {
        case cancelled = "Authorization cancelled"
        case missingService = "Xray service not installed"
        case stale = "Config changed — refresh"
        case power = "Power change failed"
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

    mutating func observe(_ snapshot: XrayStatus) {
        if nextConfig != snapshot.configID || snapshot.core == .on && action == nil {
            next = nil
            nextConfig = nil
        }
    }

    mutating func step(after snapshot: XrayStatus?, expired: Bool) -> Step {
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
