import Darwin
import Foundation

private func isAuthorized(_ user: uid_t) -> Bool {
    var console = stat()
    var app = stat()
    guard lstat("/dev/console", &console) == 0,
        lstat(ProbeServiceIdentity.installation, &app) == 0,
        app.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR)
    else { return false }

    return ProbePolicy.permits(user: user, console: console.st_uid, owner: app.st_uid)
}

private func readManagedConfig(_ configID: String) -> Data? {
    for prefix in ["/opt/homebrew", "/usr/local"] {
        let fd = open(
            "\(prefix)/etc/xray/config.json", O_RDONLY | O_NOFOLLOW_ANY | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { continue }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, ProbePolicy.matches(configID, file: info),
            let data = try? file.read(upToCount: Int(info.st_size)), data.count == info.st_size,
            fstat(fd, &info) == 0, ProbePolicy.matches(configID, file: info),
            ProbePolicy.isManaged(data)
        else { continue }

        return data
    }

    return nil
}

private final class ProbeSession: NSObject, ProbeService {
    private let user: uid_t
    private let worker = Process()
    private var started = false

    init(user: uid_t) {
        self.user = user
    }

    func testTunnels(_ configID: String, reply: @escaping (FileHandle?, Bool) -> Void) {
        guard !started, isAuthorized(user) else {
            reply(nil, false)

            return
        }

        started = true
        guard let config = readManagedConfig(configID) else {
            reply(nil, true)

            return
        }

        let input = Pipe()
        let output = Pipe()
        // Only the system privilege drop runs as root. No client-supplied path, argv or environment.
        worker.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        worker.arguments = [
            "-n", "-H", "-u", "#\(user)", "--",
            ProbeServiceIdentity.installation + "/Contents/Resources/Setup.command", "--probe",
        ]
        worker.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        worker.currentDirectoryURL = URL(fileURLWithPath: "/")
        worker.standardInput = input
        worker.standardOutput = output
        worker.standardError = FileHandle.nullDevice

        do {
            try worker.run()
        } catch {
            reply(nil, false)

            return
        }

        reply(output.fileHandleForReading, false)
        DispatchQueue.global().async {
            let writer = input.fileHandleForWriting
            defer { try? writer.close() }
            try? writer.write(contentsOf: config)
        }
    }

    func stop() {
        if worker.isRunning {
            worker.terminate()
        }
    }
}

private final class ProbeListener: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection)
        -> Bool
    {
        let user = connection.effectiveUserIdentifier
        guard isAuthorized(user),
            let requirement = ProbeServiceIdentity.requirement(for: ProbeServiceIdentity.app)
        else { return false }

        let session = ProbeSession(user: user)
        connection.setCodeSigningRequirement(requirement)
        connection.exportedInterface = NSXPCInterface(with: ProbeService.self)
        connection.exportedObject = session
        connection.invalidationHandler = { session.stop() }
        connection.interruptionHandler = { session.stop() }
        connection.resume()

        return true
    }
}

signal(SIGPIPE, SIG_IGN)
private let delegate = ProbeListener()
let listener = NSXPCListener(machServiceName: ProbeServiceIdentity.helper)
listener.delegate = delegate
listener.resume()
dispatchMain()
