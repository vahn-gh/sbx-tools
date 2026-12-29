import SwiftUI

private enum Connection: String {
    case off = "OFF"
    case connecting = "CONNECTING"
    case connected = "CONNECTED"
    case error = "ERROR"

    var coreOn: Bool { self == .connecting || self == .connected }
}

struct TerminalPanel: View {
    private let tunnels = MockTunnel.samples
    @State private var completed = 0
    @State private var selection: Int?
    @State private var connection = Connection.off

    var body: some View {
        HStack(spacing: 0) {
            TunnelList(
                tunnels: tunnels, completed: completed, selection: $selection,
                connection: connection
            )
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
        .task {
            completed = 0
            for index in tunnels.indices {
                do {
                    try await Task.sleep(for: .milliseconds(500))
                } catch {
                    return
                }

                completed = index + 1
            }
        }
        .task(id: connection) {
            guard connection == .connecting, let selection else { return }

            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }

            connection = tunnels[selection].latency == nil ? .error : .connected
        }
        .onDisappear { connection = .off }
    }

    private var metal: some View {
        Image(nsImage: NSImage(named: "top-view-surface-made-metal.jpg")!)
            .resizable()
            .scaledToFill()
            .saturation(0.5)
    }

    private var controls: some View {
        VStack(spacing: 18) {
            lamp(.green, state: .connected)
            lamp(.yellow, state: .connecting)
            lamp(.red, state: .error)
            Button {
                connection = connection == .off ? .connecting : .off
            } label: {
                powerButton
            }
            .buttonStyle(.plain)
            .disabled(selection.map { $0 >= completed } ?? true)
            .accessibilityLabel("Demo connection")
            .accessibilityValue(Text(verbatim: connection.rawValue))
        }
        .frame(width: 100)
        .foregroundStyle(Color(white: 0.6))
        .animation(.easeInOut(duration: 0.18), value: connection)
    }

    private var powerButton: some View {
        let isOn = true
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

    private func lamp(_ color: Color, state: Connection) -> some View {
        let lit = connection == state

        return VStack(spacing: 6) {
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
            Text(verbatim: state.rawValue)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.6)
                .opacity(0.5)
        }
        .accessibilityHidden(true)
    }

    private let housing = RoundedRectangle(cornerRadius: 40, style: .circular)
}

private struct MockTunnel {
    let name: String
    let latency: Int?

    var result: String { latency.map { "\($0) ms" } ?? "FAILED" }

    static let samples = [
        MockTunnel(name: "Amsterdam 01", latency: 42),
        MockTunnel(name: "Berlin 01", latency: 38),
        MockTunnel(name: "Frankfurt 01", latency: nil),
        MockTunnel(name: "Helsinki 01", latency: 61),
        MockTunnel(name: "London 01", latency: 49),
        MockTunnel(name: "London 02", latency: 54),
        MockTunnel(name: "Paris 01", latency: 46),
        MockTunnel(name: "Singapore 01", latency: 182),
        MockTunnel(name: "Stockholm 01", latency: nil),
        MockTunnel(name: "Tokyo 01", latency: 221),
        MockTunnel(name: "Vienna 01", latency: 55),
        MockTunnel(name: "Zurich 01", latency: 39),
    ]
}

private struct TunnelList: View {
    let tunnels: [MockTunnel]
    let completed: Int
    @Binding var selection: Int?
    let connection: Connection

    var body: some View {
        GeometryReader { viewport in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: "sbx — DEMO")

                            if tunnels.isEmpty {
                                Text("No tunnels")
                            } else {
                                Text(verbatim: "\(completed)/\(tunnels.count) tunnels tested")
                                    .font(.system(size: 14, design: .monospaced))
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 5) {
                            Text(verbatim: connection.rawValue)
                            Text(
                                verbatim:
                                    "CORE \(connection.coreOn ? "ON" : "OFF")  TUN \(connection == .connected ? "ON" : "OFF")"
                            )
                        }
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    }

                    if !tunnels.isEmpty {
                        rows
                            .disabled(connection != .off)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 10)
                .overlay(alignment: .topTrailing) {
                    GeometryReader { content in
                        if content.size.height > viewport.size.height {
                            let scale = viewport.size.height / content.size.height
                            let offset = -content.frame(in: .named("tunnels")).minY
                            Capsule()
                                .frame(width: 3, height: viewport.size.height * scale)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                // Undo the content's scroll, then move the thumb proportionally.
                                .offset(y: offset + offset * scale)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: "tunnels")
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(tunnels.indices, id: \.self) { index in
                Button {
                    selection = index
                } label: {
                    HStack {
                        Text(verbatim: tunnels[index].name)
                        Spacer()
                        Text(
                            verbatim: index < completed ? tunnels[index].result : "PENDING")
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 26)
                    .background(selection == index ? Color.green.opacity(0.32) : .clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 14, design: .monospaced))
    }
}

private struct CRTScreen: ViewModifier {
    private let glass = RoundedRectangle(cornerRadius: 14)

    func body(content: Content) -> some View {
        content
            .font(.system(size: 17, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color(red: 0.48, green: 1, blue: 0.65))
            .shadow(color: .green.opacity(0.65), radius: 5)
            .padding(26)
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
