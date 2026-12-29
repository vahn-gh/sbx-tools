import SwiftUI

struct TerminalPanel: View {
    var body: some View {
        CRTScreen()
            .padding(.horizontal, 22)
            .padding(.top, 46)
            .padding(.bottom, 22)
            .frame(width: 440, height: 324)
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
    let result: String

    static let samples = [
        MockTunnel(name: "Amsterdam 01", result: "42 ms"),
        MockTunnel(name: "Berlin 01", result: "38 ms"),
        MockTunnel(name: "Frankfurt 01", result: "FAILED"),
        MockTunnel(name: "Helsinki 01", result: "61 ms"),
        MockTunnel(name: "London 01", result: "49 ms"),
        MockTunnel(name: "London 02", result: "54 ms"),
        MockTunnel(name: "Paris 01", result: "46 ms"),
        MockTunnel(name: "Singapore 01", result: "182 ms"),
        MockTunnel(name: "Stockholm 01", result: "FAILED"),
        MockTunnel(name: "Tokyo 01", result: "221 ms"),
        MockTunnel(name: "Vienna 01", result: "55 ms"),
        MockTunnel(name: "Zurich 01", result: "39 ms"),
    ]
}

private struct TunnelList: View {
    private let tunnels = MockTunnel.samples
    @State private var completed = 0
    @State private var selection: Int?

    var body: some View {
        GeometryReader { viewport in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: "sbx — DEMO")

                    if tunnels.isEmpty {
                        Text("No tunnels")
                    } else {
                        Text(verbatim: "\(completed)/\(tunnels.count) tunnels tested")
                            .font(.system(size: 14, design: .monospaced))
                        rows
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

private struct CRTScreen: View {
    private let glass = RoundedRectangle(cornerRadius: 38, style: .continuous)

    var body: some View {
        TunnelList()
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
