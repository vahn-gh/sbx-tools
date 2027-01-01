import Combine
import Foundation
import ServiceManagement

@MainActor
final class TunnelTests: ObservableObject {
    private let service = SMAppService.daemon(plistName: ProbeServiceIdentity.helper + ".plist")
    private var connection: NSXPCConnection?
    @Published private(set) var access = HelperAccess.unavailable
    @Published private(set) var registrationFailed = false
    @Published private(set) var progress: ProbeProgress?

    func refreshAccess() {
        let installed = Bundle.main.bundleURL.path == ProbeServiceIdentity.installation
        access = HelperAccess(installed: installed, status: service.status)
    }

    func enableHelper() {
        refreshAccess()
        guard access == .enable else { return }
        registrationFailed = false

        do {
            try service.register()
        } catch {
            registrationFailed = true
        }

        refreshAccess()
    }

    func discardStaleResults(for configID: String?) {
        if let progress, progress.configID != configID || progress.phase == .stale {
            disconnect()
            self.progress = nil
        }
    }

    func start(configID: String, tunnels: [String]) {
        refreshAccess()
        guard access == .ready, connection == nil, !tunnels.isEmpty else { return }
        progress = ProbeProgress(configID: configID, names: Set(tunnels))
        guard let requirement = ProbeServiceIdentity.requirement(for: ProbeServiceIdentity.helper)
        else {
            progress?.phase = .denied

            return
        }

        let session = NSXPCConnection(
            machServiceName: ProbeServiceIdentity.helper, options: .privileged)
        connection = session
        session.setCodeSigningRequirement(requirement)
        session.remoteObjectInterface = NSXPCInterface(with: ProbeService.self)
        let lostConnection: @Sendable () -> Void = { [weak self, weak session] in
            Task { @MainActor in
                guard let self, let session, self.connection === session else { return }
                self.failRun()
            }
        }
        session.invalidationHandler = lostConnection
        session.interruptionHandler = lostConnection
        session.resume()
        let proxy = session.remoteObjectProxyWithErrorHandler { _ in lostConnection() }
        guard let helper = proxy as? ProbeService else {
            failRun()

            return
        }

        helper.testTunnels(configID) { [weak self, weak session] output, stale in
            Task { @MainActor in
                guard let self, let session, self.connection === session else { return }
                guard let output else {
                    self.progress?.phase = stale ? .stale : .interrupted
                    self.disconnect()

                    return
                }

                await self.consume(output, from: session)
            }
        }
    }

    private func consume(_ output: FileHandle, from session: NSXPCConnection) async {
        defer { try? output.close() }

        do {
            for try await line in output.bytes.lines {
                guard connection === session else { return }
                progress?.receive(line)

                if progress?.phase.active != true {
                    break
                }
            }
        } catch {
            // A broken pipe and EOF without a completion event both mean an interrupted run.
        }

        guard connection === session else { return }

        if progress?.phase.active == true {
            progress?.phase = .interrupted
        }

        disconnect()
    }

    private func failRun() {
        let denied = progress?.phase == .starting
        progress?.phase = denied ? .denied : .interrupted
        disconnect()
        refreshAccess()
    }

    func disconnect() {
        connection?.invalidate()
        connection = nil
    }
}
