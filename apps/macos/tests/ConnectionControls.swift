// Pipe TerminalStatus.swift and this file to swift -. No processes are started.
import Foundation

func snapshot(
    _ core: XrayStatus.Indicator, id: String? = "A", name: String? = nil,
    mode: XrayStatus.Current.Mode = .automatic, tun: XrayStatus.Indicator = .unknown
) -> XrayStatus {
    XrayStatus(
        core: core, tun: tun, tunnels: ["Paris", "Berlin"], configID: id,
        current: name.map { XrayStatus.Current(name: $0, mode: mode) })
}

func checkIndicators() {
    assert(XrayStatus.Indicator.unknown.label == "UNKNOWN")
    assert(XrayStatus.Indicator.unknown.tunLabel == "?")
    assert(XrayStatus.Indicator.on.tunLabel == "ON")
    assert(XrayStatus.Indicator.off.tunLabel == "OFF")
}

func checkNextAndSwitch() {
    var control = ConnectionControl()
    let off = snapshot(.off)
    control.choose("Paris", in: off, testing: false)
    control.observe(off)
    assert(control.next == "Paris" && control.action == nil)
    control.beginPower(off, testing: false)
    assert(!control.canPower(off, testing: false))
    control.choose("Berlin", in: off, testing: false)
    let starting = control.step(after: snapshot(.on), expired: false)
    assert(starting == .wait)
    let ready = control.step(after: snapshot(.on, name: "Berlin"), expired: false)
    assert(ready == .switchTo("A", "Paris"))
    let automatic = control.step(after: snapshot(.on, name: "Paris"), expired: false)
    assert(automatic == .wait)
    let selected = snapshot(.on, name: "Paris", mode: .manual)
    let done = control.step(after: selected, expired: false)
    assert(done == .done)
    control.finish(nil, snapshot: selected)
    assert(control.next == nil && control.failure == nil)
}

func checkStaleAndBusyRequests() {
    var control = ConnectionControl()
    let off = snapshot(.off)
    assert(control.canPower(off, testing: false))
    assert(!control.canPower(off, testing: true))
    assert(!control.canPower(snapshot(.unknown), testing: false))
    assert(!control.canPower(snapshot(.off, id: nil), testing: false))
    control.choose("Paris", in: off, testing: true)
    assert(control.next == nil)
    control.choose("Paris", in: off, testing: false)
    control.beginPower(off, testing: false)
    let changed = snapshot(.on, id: "B", name: "Berlin")
    let step = control.step(after: changed, expired: false)
    assert(step == .stale)
    control.finish(.stale, snapshot: changed)
    assert(control.next == nil)
}

func checkTimeoutAndPartialSuccess() {
    var control = ConnectionControl()
    let off = snapshot(.off)
    let running = snapshot(.on, name: "Berlin")
    control.choose("Paris", in: off, testing: false)
    control.beginPower(off, testing: false)
    let late = control.step(after: running, expired: true)
    assert(late == .wait)
    control.finish(.timeout, snapshot: running)
    assert(control.next == nil && control.failure == .timeout)
    control.choose("Paris", in: running, testing: false)
    control.finish(.selection, snapshot: running)
    assert(control.failure == .selection && control.action == nil)
    control.beginPower(running, testing: false)
    let pending = control.step(after: running, expired: false)
    let stopped = control.step(after: snapshot(.off, id: nil), expired: false)
    assert(pending == .wait && stopped == .done)
}

func checkCancellationIsNotAnError() {
    var control = ConnectionControl()
    let running = snapshot(.on, name: "Paris", tun: .on)
    control.beginTUN(running)
    assert(control.action != nil)
    control.finish(.cancelled, snapshot: running)
    assert(control.failure == .cancelled && !control.hasError)
    control.beginTUN(running)
    control.finish(.tunRestart, snapshot: running)
    assert(control.hasError)
}

checkIndicators()
checkNextAndSwitch()
checkStaleAndBusyRequests()
checkTimeoutAndPartialSuccess()
checkCancellationIsNotAnError()
print("5 indicator and connection control checks passed")
