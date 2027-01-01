import Foundation

struct XrayStatus: Decodable {
    enum Indicator: String, Decodable {
        case on, off, unknown

        var label: String { self == .unknown ? "?" : rawValue.uppercased() }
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
    let current: Current?
}

enum TerminalStatus {
    case checking, needsSetup, needsUpdate, unavailable
    case ready(XrayStatus)

    static func load(from script: URL) async -> TerminalStatus {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: readStatus(from: script))
            }
        }
    }

    private static func readStatus(from script: URL) -> TerminalStatus {
        let output = Pipe()
        let process = Process()
        process.executableURL = script
        process.arguments = ["--status"]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = output

        do {
            try process.run()
        } catch {
            return .unavailable
        }

        let timeout = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: timeout)
        // Drain while the CLI runs; a large subscription can fill the pipe before exit.
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        guard process.terminationReason == .exit else { return .unavailable }

        switch process.terminationStatus {
        case 0:
            guard let status = try? JSONDecoder().decode(XrayStatus.self, from: data) else {
                return .unavailable
            }

            return .ready(status)
        case 10:
            return .needsSetup
        case 11:
            return .needsUpdate
        default:
            return .unavailable
        }
    }
}
