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

private struct CRTScreen: View {
    private let glass = RoundedRectangle(cornerRadius: 38, style: .continuous)

    var body: some View {
        Text(verbatim: "sbx — DEMO")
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
