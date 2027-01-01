import Foundation
import ServiceManagement

enum HelperAccess {
    case install, enable, approve, ready, unavailable

    init(installed: Bool, status: SMAppService.Status) {
        guard installed else {
            self = .install

            return
        }

        switch status {
        case .notRegistered: self = .enable
        case .requiresApproval: self = .approve
        case .enabled: self = .ready
        default: self = .unavailable
        }
    }
}

private enum ProbeEvent: Decodable {
    case start(Int)
    case result(String, Int?)
    case complete

    private enum Key: CodingKey { case event, total, name, latency }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)

        switch try fields.decode(String.self, forKey: .event) {
        case "start": self = .start(try fields.decode(Int.self, forKey: .total))
        case "result":
            self = .result(
                try fields.decode(String.self, forKey: .name),
                try fields.decode(Int?.self, forKey: .latency))
        case "complete": self = .complete
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .event, in: fields, debugDescription: "Unknown probe event")
        }
    }
}

struct ProbeProgress {
    enum Phase {
        case starting, testing, complete, interrupted, denied, stale

        var active: Bool { self == .starting || self == .testing }
    }

    let configID: String
    let names: Set<String>
    var phase = Phase.starting
    private(set) var results: [String: String] = [:]

    var summary: String {
        switch phase {
        case .starting: return "Starting tests…"
        case .testing, .complete: return "\(results.count)/\(names.count) tunnels tested"
        case .interrupted: return "Test interrupted"
        case .denied: return "Helper access denied"
        case .stale: return "Config changed"
        }
    }

    mutating func receive(_ line: String) {
        guard phase.active else { return }
        guard let event = try? JSONDecoder().decode(ProbeEvent.self, from: Data(line.utf8)) else {
            phase = .interrupted

            return
        }

        switch event {
        case .start(let total) where phase == .starting:
            phase = total == names.count ? .testing : .stale
        case .result(let name, let latency) where phase == .testing:
            guard names.contains(name) else {
                phase = .stale

                return
            }

            guard (latency ?? 0) >= 0 else {
                phase = .interrupted

                return
            }

            if results[name] == nil {
                results[name] = latency.map { "\($0) ms" } ?? "FAILED"
            }
        case .complete where phase == .testing && results.count == names.count:
            phase = .complete
        default:
            phase = .interrupted
        }
    }
}
