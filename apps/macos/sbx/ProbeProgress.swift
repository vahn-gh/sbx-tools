import Foundation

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

enum PingOrder {
    case fastest, slowest

    var label: String { self == .fastest ? "Sort ↓" : "Sort ↑" }

    mutating func toggle() {
        self = self == .fastest ? .slowest : .fastest
    }
}

struct ProbeFilters {
    var protocols: Set<String> = []
    var countries: Set<String> = []
}

struct ProbeOptions {
    private struct Tunnel {
        let name: String
        let transport: String
        let countries: Set<String>
    }

    private static let regions = Set(Locale.Region.isoRegions.map(\.identifier)).union(["UK", "EU"])
    private let tunnels: [Tunnel]
    let protocols: [String]
    let countries: [String]
    var filters: ProbeFilters

    init(names: [String], filters: ProbeFilters = ProbeFilters()) {
        // sb-gen tags each tunnel as "protocol | subscription name". No config read needed.
        tunnels = names.map { name in
            let parts = name.components(separatedBy: " | ")
            let prefix = parts.count > 1 ? parts[0].lowercased() : ""
            let known = ["vless", "vmess", "trojan", "shadowsocks", "hysteria2"]
            let transport = known.contains(prefix) ? prefix.uppercased() : "Other"
            let codes = Self.countryCodes(in: name)

            return Tunnel(
                name: name, transport: transport, countries: codes.isEmpty ? ["Other"] : codes)
        }
        protocols = Set(tunnels.map(\.transport)).sorted()
        countries = Set(tunnels.flatMap(\.countries)).sorted()
        self.filters = filters
    }

    private static func countryCodes(in name: String) -> Set<String> {
        let words = name.split { !$0.isASCII || (!$0.isLetter && !$0.isNumber) }
        var codes = Set(words.filter { $0.count == 2 }.map { $0.uppercased() })

        for character in name {
            let pair = character.unicodeScalars
            guard pair.count == 2, pair.allSatisfy({ (0x1F1E6...0x1F1FF).contains($0.value) })
            else { continue }
            let letters = pair.map { UInt8($0.value - 0x1F1E6 + 65) }
            codes.insert(String(decoding: letters, as: UTF8.self))
        }

        return codes.intersection(regions)
    }

    var matchingNames: [String] {
        tunnels.compactMap { tunnel in
            guard filters.protocols.isEmpty || filters.protocols.contains(tunnel.transport),
                filters.countries.isEmpty || !filters.countries.isDisjoint(with: tunnel.countries)
            else { return nil }

            return tunnel.name
        }
    }
}

struct ProbeProgress {
    enum Result: Equatable {
        case latency(Int)
        case failed

        var label: String {
            switch self {
            case .latency(let ms): return "\(ms) ms"
            case .failed: return "FAILED"
            }
        }
    }

    enum Phase {
        case starting, testing, complete, interrupted, cancelled, denied, stale

        var active: Bool { self == .starting || self == .testing }
    }

    let configID: String
    let names: Set<String>
    var filters = ProbeFilters()
    var phase = Phase.starting
    private(set) var results: [String: Result] = [:]

    var canSort: Bool {
        !phase.active && phase != .stale && !results.isEmpty
    }

    func ordered(_ tunnels: [String], by order: PingOrder) -> [String] {
        guard canSort else { return tunnels }

        // Stable sort preserves subscription order for ties and unmeasured rows.
        return tunnels.sorted { lhs, rhs in
            switch (results[lhs], results[rhs]) {
            case (.latency(let a), .latency(let b)): return order == .fastest ? a < b : a > b
            case (.failed, .latency): return order == .slowest
            case (.latency, .failed): return order == .fastest
            case (.latency, nil): return true
            case (.failed, nil): return order == .slowest
            case (nil, .failed): return order == .fastest
            default: return false
            }
        }
    }

    func label(for name: String) -> String {
        guard names.contains(name) else { return "—" }

        return results[name]?.label ?? (phase.active ? "PENDING" : "—")
    }

    var summary: String {
        switch phase {
        case .starting: return "Starting tests…"
        case .testing, .complete: return "\(results.count)/\(names.count) tunnels tested"
        case .interrupted: return "Test interrupted"
        case .cancelled: return "Authorization cancelled"
        case .denied: return "Couldn’t read Xray config"
        case .stale: return "Config changed"
        }
    }

    mutating func finish(exitCode: Int32) {
        guard phase.active else { return }

        switch exitCode {
        case 11: phase = .cancelled
        case 12: phase = .stale
        case 14: phase = .denied
        default: phase = .interrupted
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
                results[name] = latency.map(Result.latency) ?? .failed
            }
        case .complete where phase == .testing && results.count == names.count:
            phase = .complete
        default:
            phase = .interrupted
        }
    }
}
