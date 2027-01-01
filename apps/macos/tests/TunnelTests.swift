// Isolated Swift unit checks: pipe ProbePolicy.swift, ProbeProgress.swift and this file to swift -.
// No app, daemon, XPC connection, or subprocess is started by these checks.
import Foundation

func checkHelperAccess() {
    assert(HelperAccess(installed: false, status: .enabled) == .install)
    assert(HelperAccess(installed: true, status: .notRegistered) == .enable)
    assert(HelperAccess(installed: true, status: .requiresApproval) == .approve)
    assert(HelperAccess(installed: true, status: .enabled) == .ready)
    assert(HelperAccess(installed: true, status: .notFound) == .unavailable)
    assert(ProbePolicy.permits(user: 501, console: 501, owner: 501))
    assert(!ProbePolicy.permits(user: 502, console: 501, owner: 502))
    assert(!ProbePolicy.permits(user: 501, console: 501, owner: 502))
    assert(!ProbePolicy.permits(user: 0, console: 0, owner: 0))
}

func checkConfigPolicy() {
    var info = stat()
    info.st_ino = 12
    info.st_nlink = 1
    info.st_size = 100
    info.st_mode = mode_t(S_IFREG) | 0o600
    info.st_mtimespec.tv_nsec = 7
    let identity = "0:12:100:7:0"
    assert(ProbePolicy.matches(identity, file: info))
    assert(!ProbePolicy.matches("0:12:100:6:0", file: info))
    info.st_uid = 501
    assert(!ProbePolicy.matches(identity, file: info))
    info.st_uid = 0
    info.st_mode |= 0o004
    assert(!ProbePolicy.matches(identity, file: info))
    info.st_mode = mode_t(S_IFLNK) | 0o600
    assert(!ProbePolicy.matches(identity, file: info))
    let managed = #"{"api":{"tag":"sbx-api"},"routing":{"balancers":[{"tag":"auto"}]}}"#
    assert(ProbePolicy.isManaged(Data(managed.utf8)))
    assert(!ProbePolicy.isManaged(Data(#"{"api":{"tag":"sbx-api"}}"#.utf8)))
}

func checkCompletedRun() {
    var run = ProbeProgress(configID: "config", names: ["Paris", "DE | Köln"])
    run.receive(#"{"event":"start","total":2}"#)
    run.receive(#"{"event":"result","name":"DE | Köln","latency":null}"#)
    run.receive(#"{"event":"result","name":"DE | Köln","latency":1}"#)
    assert(run.summary == "1/2 tunnels tested")
    assert(run.results["DE | Köln"] == "FAILED")
    run.receive(#"{"event":"result","name":"Paris","latency":0}"#)
    run.receive(#"{"event":"complete"}"#)
    assert(run.phase == .complete && run.summary == "2/2 tunnels tested")
    assert(run.results["Paris"] == "0 ms")
}

func checkInterruptedRun() {
    var run = ProbeProgress(configID: "config", names: ["Paris", "Oslo"])
    run.receive(#"{"event":"start","total":2}"#)
    run.receive(#"{"event":"result","name":"Paris","latency":14}"#)
    var changed = run
    changed.receive(#"{"event":"result","name":"Rome","latency":15}"#)
    assert(changed.phase == .stale)

    for event in [
        #"{"event":"complete"}"#, #"{"event":"result","name":"Oslo"}"#,
        #"{"event":"result","name":"Oslo","latency":-1}"#, "broken JSON",
    ] {
        var partial = run
        partial.receive(event)
        assert(partial.phase == .interrupted)
        assert(partial.results == ["Paris": "14 ms"])
    }
}

checkHelperAccess()
checkConfigPolicy()
checkCompletedRun()
checkInterruptedRun()
print("4 probe policy and progress checks passed")
