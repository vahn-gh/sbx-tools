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
        HStack(spacing: 22) {
            TunnelList(
                tunnels: tunnels, completed: completed, selection: $selection,
                connection: connection
            )
            .modifier(CRTScreen())
            .frame(width: 396)
            controls
        }
        .padding(22)
        .frame(height: 324)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.39), Color(white: 0.21), Color(white: 0.13)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                    .shadow(.inner(color: .black.opacity(0.9), radius: 4, y: -3))
                    .shadow(.inner(color: .white.opacity(0.4), radius: 2, y: 2))
                )
                .overlay { MetalWear().padding(5) }
        }
        .overlay {
            VStack {
                HStack {
                    screw.rotationEffect(.degrees(-26))
                    Spacer()
                    screw.rotationEffect(.degrees(60))
                }
                Spacer()
                HStack {
                    screw.rotationEffect(.degrees(18))
                    Spacer()
                    screw.rotationEffect(.degrees(-48))
                }
            }
            .padding(9)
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

    private var controls: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 20) {
                lamp(.green, state: .connected)
                lamp(.yellow, state: .connecting)
                lamp(.red, state: .error)
            }
            Rectangle()
                .fill(.black.opacity(0.65))
                .frame(height: 1)
                .shadow(color: .white.opacity(0.45), radius: 0, y: 1)
            Text("POWER")
                .tracking(2)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 2))
            Button {
                connection = connection == .off ? .connecting : .off
            } label: {
                HStack(spacing: 6) {
                    Text("OFF")
                    RoundedRectangle(cornerRadius: 5)
                        .fill(.black.opacity(0.85))
                        .frame(width: 48, height: 22)
                        .overlay {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(
                                    LinearGradient(
                                        colors: [.white, .gray, .black], startPoint: .top,
                                        endPoint: .bottom)
                                )
                                .frame(width: 22, height: 18)
                                .overlay {
                                    Capsule().fill(.black.opacity(0.6)).frame(width: 3, height: 10)
                                }
                                .offset(x: connection == .off ? -11 : 11)
                        }
                    Text("ON")
                }
            }
            .buttonStyle(.plain)
            .disabled(selection.map { $0 >= completed } ?? true)
            .accessibilityLabel("Demo connection")
            .accessibilityValue(Text(verbatim: connection.rawValue))
        }
        .frame(width: 100)
        .font(.system(size: 11, weight: .bold, design: .monospaced))
        .foregroundStyle(Color(red: 0.94, green: 0.9, blue: 0.76))
        .animation(.easeInOut(duration: 0.18), value: connection)
    }

    private func lamp(_ color: Color, state: Connection) -> some View {
        let lit = connection == state

        return HStack(spacing: 8) {
            Circle()
                .fill(color.gradient)
                .overlay { Circle().fill(.black.opacity(lit ? 0 : 0.8)) }
                .overlay { Circle().stroke(.black.opacity(0.8), lineWidth: 2) }
                .frame(width: 14, height: 14)
                .shadow(color: color.opacity(lit ? 0.9 : 0), radius: 5)
            Text(verbatim: state.rawValue)
                .tracking(0.6)
                .shadow(color: .black, radius: 0, y: 1)
        }
        .accessibilityHidden(true)
    }

    private var screw: some View {
        Circle()
            .fill(LinearGradient(colors: [.gray, .black], startPoint: .top, endPoint: .bottom))
            .overlay { Capsule().fill(.black).frame(width: 9, height: 2) }
            .overlay { Circle().stroke(.black, lineWidth: 1) }
            .frame(width: 10, height: 10)
            .shadow(color: .white.opacity(0.35), radius: 1, y: 1)
    }
}

private struct MetalWear: View {
    var body: some View {
        Canvas { context, size in
            // Keep the finish fixed across redraws, with longer scratches near the edges.
            var seed: UInt64 = 42
            func sample() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1

                return CGFloat(seed >> 32) / CGFloat(UInt32.max)
            }

            var wear = Path()
            for _ in 0..<6500 {
                let x = sample() * size.width
                let y = sample() * size.height
                let edge = min(x, size.width - x, y, size.height - y)
                let length = sample() * (edge < 3 ? 5 : 1.5)
                wear.move(to: CGPoint(x: x, y: y))
                wear.addLine(to: CGPoint(x: x + length, y: y + length * (sample() - 0.5)))
            }

            context.stroke(wear, with: .color(.black.opacity(0.35)), lineWidth: 0.8)
            context.translateBy(x: 0, y: 0.7)
            context.stroke(wear, with: .color(.white.opacity(0.2)), lineWidth: 0.6)
        }
    }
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
    private let glass = RoundedRectangle(cornerRadius: 38, style: .continuous)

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
    }
}
