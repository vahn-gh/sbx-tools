// Pipe ProbeProgress.swift and this file to swift -. Uses synthetic events only.
import Foundation

func checkProbeExit() {
    for (code, phase) in [
        (11, ProbeProgress.Phase.cancelled), (12, .stale), (14, .denied), (1, .interrupted),
    ] {
        var run = ProbeProgress(configID: "test", names: ["Paris"])
        run.finish(exitCode: Int32(code))
        assert(run.phase == phase && !run.phase.active)
    }
}

func checkProbeFilters() {
    let names = [
        "vless | 🇩🇪 Frankfurt", "trojan | pl/Warsaw", "vmess | DE-2",
        "vless | PL 🇩🇪", "shadowsocks | Denver", "Unlabelled",
    ]
    var options = ProbeOptions(names: names)
    assert(options.matchingNames == names)
    assert(options.countries == ["DE", "Other", "PL"])
    assert(options.protocols.contains("SHADOWSOCKS"))
    options.filters.protocols = ["VLESS", "TROJAN"]
    options.filters.countries = ["DE"]
    assert(options.matchingNames == [names[0], names[3]])
    options.filters.countries.insert("PL")
    assert(options.matchingNames == [names[0], names[1], names[3]])
    options.filters.protocols = ["SHADOWSOCKS"]
    assert(options.matchingNames.isEmpty)
    options.filters.countries = ["Other"]
    assert(options.matchingNames == [names[4]])
    options.filters = ProbeFilters()
    assert(options.matchingNames == names)
}

func checkFilteredProgress() {
    var run = ProbeProgress(configID: "test", names: ["Rome"])
    run.receive(#"{"event":"start","total":1}"#)
    assert(run.label(for: "Paris") == "—")
    assert(run.label(for: "Rome") == "PENDING")
    run.receive(#"{"event":"result","name":"Rome","latency":22}"#)
    run.receive(#"{"event":"complete"}"#)
    assert(run.phase == .complete && run.summary == "1/1 tunnels tested")
    assert(run.label(for: "Rome") == "22 ms")
    assert(run.label(for: "Paris") == "—")
}

func checkCompletedRun() {
    var run = ProbeProgress(configID: "config", names: ["Paris", "DE | Köln"])
    run.receive(#"{"event":"start","total":2}"#)
    run.receive(#"{"event":"result","name":"DE | Köln","latency":null}"#)
    run.receive(#"{"event":"result","name":"DE | Köln","latency":1}"#)
    assert(run.summary == "1/2 tunnels tested")
    assert(run.results["DE | Köln"] == .failed)
    run.receive(#"{"event":"result","name":"Paris","latency":0}"#)
    run.receive(#"{"event":"complete"}"#)
    assert(run.phase == .complete && run.summary == "2/2 tunnels tested")
    assert(run.results["Paris"]?.label == "0 ms")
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
        assert(partial.results == ["Paris": .latency(14)])
    }
}

func checkPingOrder() {
    let names = ["Failed", "Paris", "Rome", "Rejected", "Berlin", "Pending", "Oslo"]
    var run = ProbeProgress(configID: "test", names: Set(names))
    run.receive(#"{"event":"start","total":7}"#)
    run.receive(#"{"event":"result","name":"Failed","latency":null}"#)
    run.receive(#"{"event":"result","name":"Paris","latency":120}"#)
    run.receive(#"{"event":"result","name":"Berlin","latency":9}"#)
    run.receive(#"{"event":"result","name":"Rome","latency":9}"#)
    run.receive(#"{"event":"result","name":"Rejected","latency":null}"#)
    run.receive(#"{"event":"result","name":"Oslo","latency":0}"#)
    assert(run.ordered(names, by: .fastest) == names)
    run.receive(#"{"event":"complete"}"#)
    assert(run.phase == .interrupted)
    var order = PingOrder.fastest
    assert(order.label == "Sort ↓")
    assert(
        run.ordered(names, by: order)
            == ["Oslo", "Rome", "Berlin", "Paris", "Pending", "Failed", "Rejected"])
    order.toggle()
    assert(order.label == "Sort ↑")
    assert(
        run.ordered(names, by: order)
            == ["Failed", "Rejected", "Paris", "Rome", "Berlin", "Oslo", "Pending"])
    order.toggle()
    assert(order == .fastest)
    run.phase = .stale
    assert(!run.canSort)
    assert(run.ordered(names, by: order) == names)
}

checkProbeExit()
checkProbeFilters()
checkFilteredProgress()
checkCompletedRun()
checkInterruptedRun()
checkPingOrder()
print("6 probe filter, exit, progress and sorting checks passed")
