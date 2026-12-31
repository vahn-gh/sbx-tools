import SwiftUI

struct TerminalPanel: View {
    private enum SetupState {
        case checking, needed, opening, failed, complete
    }

    @State private var setup = SetupState.checking
    private let script = Bundle.main.url(forResource: "Setup", withExtension: "command")

    var body: some View {
        HStack(spacing: 0) {
            setupScreen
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
            guard let script else {
                setup = .failed

                return
            }

            setup = await Self.checkSetup(script) ? .complete : .needed
        }
    }

    private var setupScreen: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("sbx")

            switch setup {
            case .checking:
                Text("Checking setup…")
            case .complete:
                Text("Setup complete")
            case .needed, .opening, .failed:
                Text(
                    setup == .failed
                        ? "Couldn’t open setup in Terminal. Try again."
                        : "Install and configure sbx in Terminal."
                )
                .font(.system(size: 14, design: .monospaced))
                Button {
                    Task { await openSetup() }
                } label: {
                    Text("Set Up")
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .overlay { RoundedRectangle(cornerRadius: 4).stroke() }
                }
                .buttonStyle(.plain)
                .disabled(setup == .opening)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private static func checkSetup(_ script: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            let check = Process()
            check.executableURL = script
            check.arguments = ["--check"]
            check.standardInput = FileHandle.nullDevice
            check.terminationHandler = { process in
                continuation.resume(returning: process.terminationStatus == 0)
            }

            do {
                try check.run()
            } catch {
                continuation.resume(returning: false)
            }
        }
    }

    private func openSetup() async {
        let workspace = NSWorkspace.shared
        guard let script,
            let terminal = workspace.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        else {
            setup = .failed

            return
        }

        setup = .opening

        do {
            try await workspace.open([script], withApplicationAt: terminal, configuration: .init())
            setup = .needed
        } catch {
            setup = .failed
        }
    }

    private var metal: some View {
        Image(nsImage: NSImage(named: "top-view-surface-made-metal.jpg")!)
            .resizable()
            .scaledToFill()
            .saturation(0.5)
    }

    private var controls: some View {
        VStack(spacing: 18) {
            lamp(.green, label: "CONNECTED", lit: false)
            lamp(.yellow, label: "CONNECTING", lit: false)
            lamp(.red, label: "ERROR", lit: false)
            powerButton(isOn: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Power unavailable")
                .disabled(true)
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
        .accessibilityHidden(true)
    }

    private let housing = RoundedRectangle(cornerRadius: 40, style: .circular)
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
