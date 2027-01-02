import SwiftUI

struct TerminalPanel: View {
    @ObservedObject var session: TerminalSession
    private var status: TerminalStatus { session.status }
    @State private var opening = false
    @State private var launchFailed = false
    @State private var showPowerHelp = false
    @State private var showingTestOptions = false
    private let script = Bundle.main.url(forResource: "Setup", withExtension: "command")

    var body: some View {
        HStack(spacing: 0) {
            screen
                .modifier(CRTScreen())
                .frame(width: 396)
                .padding(26)
            controls
                .padding(.horizontal, 12)
        }
        .frame(height: 324)
        .background {
            LinearGradient(
                colors: [Color(white: 0.41), Color(white: 0.29)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .overlay {
                metal.brightness(-0.09).opacity(0.6)
            }
        }
        .clipShape(housing)
        .overlay {
            housing.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.25), .black.opacity(0.8)],
                    startPoint: .top, endPoint: .bottom), lineWidth: 3)
        }
        .task { await session.refresh() }
    }

    private var screen: some View {
        VStack(alignment: .leading, spacing: 12) {
            if case .ready(let snapshot) = status {
                HStack {
                    if showingTestOptions {
                        Text("TEST OPTIONS")
                    } else if snapshot.tunnels?.isEmpty == false {
                        headerButton(session.pingOrder.label) { session.pingOrder.toggle() }
                            .disabled(session.progress?.canSort != true)
                            .help("Sort by ping: ↓ lowest first, ↑ highest first")
                    }

                    Spacer()
                    tunControl(snapshot)

                    if !showingTestOptions && snapshot.configID != nil
                        && snapshot.tunnels?.isEmpty == false
                    {
                        headerButton("Test") { showingTestOptions = true }
                            .disabled(session.busy || session.control.hasError)
                    }
                }
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
            }

            switch status {
            case .checking:
                Text("Checking status…")
            case .needsSetup:
                setupPrompt(
                    "Set up sbx in Terminal to connect and test tunnels.",
                    button: "Set Up")
            case .unavailable:
                Text("Couldn’t read Xray status.")
                screenButton("Retry") {
                    Task { await session.refresh() }
                }
            case .ready(let snapshot) where showingTestOptions:
                TestOptionsScreen(
                    options: ProbeOptions(
                        names: snapshot.tunnels ?? [],
                        filters: session.progress?.filters ?? ProbeFilters()),
                    back: { showingTestOptions = false },
                    start: { names, filters in
                        showingTestOptions = false
                        session.testTunnels(names: names, filters: filters)
                    })
            case .ready(let snapshot):
                if snapshot.core == .off, let next = session.control.next {
                    Text(verbatim: "NEXT  \(next)").lineLimit(1).truncationMode(.middle)
                } else if let current = snapshot.current {
                    Text(verbatim: "\(current.mode.rawValue.uppercased())  \(current.name)")
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(snapshot.core == .off ? "No active server" : "Selection unavailable")
                }

                actions(snapshot)

                if showPowerHelp, let reason = session.powerBlocker, session.control.action == nil {
                    Text(reason).font(.system(size: 12, design: .monospaced))
                }

                if let tunnels = snapshot.tunnels, snapshot.configID != nil {
                    if tunnels.isEmpty {
                        Text("No tunnels")
                    } else {
                        TunnelList(
                            tunnels: session.progress?.ordered(tunnels, by: session.pingOrder)
                                ?? tunnels,
                            current: snapshot.current?.name,
                            next: snapshot.core == .off ? session.control.next : nil,
                            progress: session.progress,
                            canChoose: !session.busy && snapshot.core != .unknown,
                            choose: session.choose)
                    }
                } else if !session.busy, session.control.failure != .missingService {
                    setupPrompt("Tunnel list unavailable or out of date.", button: "Refresh List")
                }
            }
        }
        .font(.system(size: 14, design: .monospaced))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func actions(_ snapshot: XrayStatus) -> some View {
        HStack(spacing: 8) {
            if let action = session.control.action {
                Text(action.label)
            } else if session.control.failure == .missingService {
                setupPrompt("Xray service not installed.", button: "Set Up")
            } else if let failure = session.control.failure {
                Text(failure.rawValue)

                if session.control.hasError {
                    Spacer()
                    screenButton("Refresh") { Task { await session.refresh(dismissFailure: true) } }
                }
            } else if session.progress?.phase == .stale {
                Text("Config changed")
                Spacer()
                screenButton("Refresh") { Task { await session.refresh() } }
            } else if (snapshot.core == .unknown || snapshot.tun == .unknown) && !session.busy {
                screenButton("Refresh") { Task { await session.refresh() } }
            }
        }
        .font(.system(size: 12, design: .monospaced))
    }

    private func headerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .underline()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func tunControl(_ snapshot: XrayStatus) -> some View {
        let enabled = session.canToggleTUN && !showingTestOptions
        let action = snapshot.tun == .on ? "Turn TUN off" : "Turn TUN on"

        return Button {
            session.toggleTUN()
        } label: {
            Text(verbatim: "TUN \(snapshot.tun.tunLabel)")
                .underline(enabled)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(enabled ? action : "TUN \(snapshot.tun.tunLabel)")
        .help(enabled ? "\(action) (restarts Xray)" : snapshot.tun.tunExplanation)
    }

    @ViewBuilder
    private func setupPrompt(_ message: String, button: String) -> some View {
        Text(launchFailed ? "Couldn’t open setup in Terminal. Try again." : message)
        screenButton(button) {
            Task { await openSetup() }
        }
        .disabled(opening)
    }

    private func openSetup() async {
        let workspace = NSWorkspace.shared
        guard let script,
            let terminal = workspace.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        else {
            launchFailed = true

            return
        }

        opening = true
        launchFailed = false
        defer { opening = false }

        do {
            try await workspace.open([script], withApplicationAt: terminal, configuration: .init())

            if session.control.failure == .missingService {
                session.dismissFailure()
            }
        } catch {
            launchFailed = true
        }
    }

    private var metal: some View {
        Image(nsImage: NSImage(named: "top-view-surface-made-metal.jpg")!)
            .resizable()
            .scaledToFill()
            .saturation(0.5)
    }

    private var controls: some View {
        let snapshot = status.snapshot
        let running = snapshot?.core == .on
        let pending = session.control.action != nil
        let failed = session.control.hasError
        let powerLabel = running ? "Stop Xray" : "Start Xray"
        let blocker = showingTestOptions ? "Go back to use Power." : session.powerBlocker

        return VStack(spacing: 18) {
            lamp(.yellow, label: "TUN", lit: snapshot?.tun == .on)
            lamp(
                .green, label: "CONNECTED",
                lit: running && snapshot?.current != nil && !pending && !failed)
            lamp(.red, label: "ERROR", lit: failed)
            Button {
                session.togglePower()
                showPowerHelp = session.control.action == nil && session.powerBlocker != nil
            } label: {
                powerButton(isOn: running)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(showingTestOptions)
            .opacity(blocker == nil ? 1 : 0.6)
            .accessibilityLabel(powerLabel)
            .help(blocker ?? powerLabel)
        }
        .frame(width: 100)
        .foregroundStyle(Color(white: 0.6))
    }

    private func powerButton(isOn: Bool) -> some View {
        let ivory = Color(red: 1, green: 0.96, blue: 0.82)

        return ZStack {
            Circle().fill(.black)
            Circle()
                .fill(
                    LinearGradient(
                        colors: [.white, ivory, Color(white: 0.58), Color(white: 0.12)],
                        startPoint: .top, endPoint: .bottom)
                )
                .padding(2)
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.36, green: 0.02, blue: 0.03),
                            Color(red: 0.67, green: 0.12, blue: 0.14),
                            Color(red: 0.93, green: 0.42, blue: 0.42),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    .shadow(.inner(color: .black.opacity(0.75), radius: 3))
                )
                .overlay {
                    Circle().trim(from: 0.61, to: 0.89)
                        .stroke(.white.opacity(0.8), lineWidth: 1.5)
                        .blur(radius: 0.7)
                        .padding(3)
                }
                .brightness(isOn ? 0.08 : -0.1)
                .shadow(color: .black, radius: 2, y: isOn ? 1 : 3)
                .padding(8)
                .overlay {
                    Image(systemName: "power")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(ivory.opacity(isOn ? 1 : 0.58))
                        .shadow(color: ivory.opacity(isOn ? 0.9 : 0), radius: 3)
                }
                .offset(y: isOn ? 1 : -1)
        }
        .frame(width: 52, height: 52)
        .shadow(color: .black.opacity(0.8), radius: 3, y: 2)
    }

    private func lamp(_ color: Color, label: String, lit: Bool) -> some View {
        VStack(spacing: 6) {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white.opacity(lit ? 0.8 : 0.05), color, .black],
                        center: UnitPoint(x: 0.48, y: 0.55), startRadius: 0, endRadius: 15)
                )
                .background(color, in: Circle())
                .overlay { Circle().fill(.black.opacity(lit ? 0 : 0.76)) }
                .overlay {
                    Ellipse()
                        .fill(.white.opacity(lit ? 0.85 : 0.38))
                        .frame(width: 8, height: 4)
                        .rotationEffect(.degrees(-32))
                        .offset(x: -4, y: -5)
                }
                .frame(width: 24, height: 24)
                .shadow(color: color.opacity(lit ? 0.85 : 0), radius: 6)
                .background {
                    metal
                        .scaleEffect(3)
                        .brightness(-0.18)
                        .frame(width: 36, height: 36)
                        .clipShape(Circle())
                        .overlay {
                            Circle().strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.45), .black],
                                    startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.5)
                            Circle().fill(.black.opacity(0.9)).padding(3)
                        }
                        .shadow(color: .black, radius: 2, y: 1)
                }
                .padding(6)
            Text(verbatim: label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.6)
                .opacity(0.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private let housing = RoundedRectangle(cornerRadius: 40, style: .circular)
}

private func screenButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(verbatim: title)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .overlay { RoundedRectangle(cornerRadius: 4).stroke() }
    }
    .buttonStyle(.plain)
}

private struct TestOptionsScreen: View {
    @State var options: ProbeOptions
    let back: () -> Void
    let start: ([String], ProbeFilters) -> Void

    var body: some View {
        let matches = options.matchingNames

        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                screenButton("Back", action: back)
                screenButton("Reset") { options.filters = ProbeFilters() }
                Spacer()
                screenButton("Start (\(matches.count))") {
                    start(matches, options.filters)
                }
                .disabled(matches.isEmpty)
                .opacity(matches.isEmpty ? 0.45 : 1)
            }

            CRTScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    choices(
                        "PROTOCOLS", options.protocols, selection: $options.filters.protocols,
                        width: 96)
                    choices(
                        "COUNTRIES", options.countries, selection: $options.filters.countries,
                        width: 58)
                }
            }
        }
        .font(.system(size: 12, weight: .semibold, design: .monospaced))
    }

    private func choices(
        _ title: String, _ values: [String], selection: Binding<Set<String>>, width: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 6)], spacing: 6) {
                ForEach(["All"] + values, id: \.self) { value in
                    let selected =
                        value == "All"
                        ? selection.wrappedValue.isEmpty : selection.wrappedValue.contains(value)
                    Button {
                        if value == "All" {
                            selection.wrappedValue.removeAll()
                        } else if selected {
                            selection.wrappedValue.remove(value)
                        } else {
                            selection.wrappedValue.insert(value)
                        }
                    } label: {
                        Text(verbatim: value)
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .background(Color.green.opacity(selected ? 0.32 : 0))
                            .overlay {
                                RoundedRectangle(cornerRadius: 3).stroke().opacity(
                                    selected ? 1 : 0.4)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

private struct CRTScrollView<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { viewport in
            ScrollView(showsIndicators: false) {
                content()
                    .padding(.trailing, 6)
                    .overlay(alignment: .topTrailing) {
                        GeometryReader { content in
                            if content.size.height > viewport.size.height {
                                let scale = viewport.size.height / content.size.height
                                let offset = -content.frame(in: .named("crtScroll")).minY
                                Capsule()
                                    .frame(width: 3, height: viewport.size.height * scale)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                    .offset(y: offset + offset * scale)
                            }
                        }
                        .allowsHitTesting(false)
                    }
            }
            .coordinateSpace(name: "crtScroll")
        }
    }
}

private struct TunnelList: View {
    private enum ScrollTarget { case top }

    let tunnels: [String]
    let current: String?
    let next: String?
    let progress: ProbeProgress?
    let canChoose: Bool
    let choose: (String) -> Void

    private var selection: String? { next ?? current }
    private var testing: Bool { progress?.phase.active == true }

    var body: some View {
        ScrollViewReader { reader in
            CRTScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id(ScrollTarget.top)

                    if let progress, progress.phase != .complete, progress.phase != .stale {
                        Text(verbatim: progress.summary)
                            .font(.system(size: 12, design: .monospaced))
                            .padding(.bottom, 4)
                    }

                    ForEach(tunnels, id: \.self) { name in
                        row(name).id(name)
                    }
                }
            }
            .onAppear {
                if testing {
                    reader.scrollTo(ScrollTarget.top, anchor: .top)
                } else {
                    revealSelection(in: reader)
                }
            }
            .onChange(of: selection) { _ in revealSelection(in: reader) }
            .onChange(of: tunnels) { _ in revealSelection(in: reader) }
        }
    }

    private func revealSelection(in reader: ScrollViewProxy) {
        guard let selection, tunnels.contains(selection) else { return }
        reader.scrollTo(selection, anchor: .center)
    }

    private func row(_ name: String) -> some View {
        Button {
            choose(name)
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if name == selection {
                    Text(verbatim: name == next ? "▷" : "▶")
                }

                if let progress, progress.phase != .stale {
                    Text(verbatim: progress.label(for: name))
                        .fixedSize()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(name == current ? Color.green.opacity(0.32) : .clear)
        .disabled(!canChoose)
    }
}

private struct CRTScreen: ViewModifier {
    private let glass = RoundedRectangle(cornerRadius: 14)

    func body(content: Content) -> some View {
        content
            .font(.system(size: 17, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color(red: 0.48, green: 1, blue: 0.65))
            .shadow(color: .green.opacity(0.65), radius: 5)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                glass.fill(
                    EllipticalGradient(
                        colors: [
                            Color(red: 0.08, green: 0.24, blue: 0.15),
                            Color(red: 0.01, green: 0.07, blue: 0.04),
                        ],
                        endRadiusFraction: 0.65
                    )
                    .shadow(.inner(color: .black, radius: 12, y: 5))
                )
            }
            .overlay {
                Canvas { context, size in
                    var lines = Path()
                    for y in stride(from: 0, to: size.height, by: 3) {
                        lines.move(to: CGPoint(x: 0, y: y))
                        lines.addLine(to: CGPoint(x: size.width, y: y))
                    }

                    context.stroke(lines, with: .color(.black.opacity(0.17)), lineWidth: 1)
                }
                .clipShape(glass)
                .allowsHitTesting(false)
            }
            .overlay {
                glass.inset(by: 4).stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.12), .clear, .green.opacity(0.08)],
                        startPoint: .top, endPoint: .bottom),
                    lineWidth: 2
                )
            }
            .background {
                glass.inset(by: -8)
                    .fill(Color(white: 0.055))
                    .overlay {
                        glass.inset(by: -8).stroke(
                            LinearGradient(
                                colors: [.black, .white.opacity(0.28)], startPoint: .top,
                                endPoint: .bottom),
                            lineWidth: 2
                        )
                    }
                    .shadow(color: .black, radius: 4, y: -2)
            }
            .background {
                glass.inset(by: -16)
                    .fill(Color(white: 0.11))
                    .overlay {
                        glass.inset(by: -16).stroke(
                            LinearGradient(
                                colors: [.gray, .black], startPoint: .top, endPoint: .bottom),
                            lineWidth: 2)
                    }
                    .shadow(color: .black, radius: 3, y: 2)
            }
    }
}
