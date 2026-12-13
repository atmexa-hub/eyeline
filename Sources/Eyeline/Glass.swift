import AppKit
import SwiftUI

struct FallbackPlate: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color = .white

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(tint.opacity(0.08))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        .white.opacity(0.72),
                                        .white.opacity(0.14),
                                        .white.opacity(0.06),
                                        .white.opacity(0.32),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.8
                            )
                    }
                    .shadow(color: .black.opacity(0.28), radius: 16, y: 8)
            }
    }
}

extension View {
    @ViewBuilder
    func eyelineGlass(cornerRadius: CGFloat = 16, interactive: Bool = false, tint: Color? = nil) -> some View {
        #if EYELINE_LIQUID_GLASS
        if #available(macOS 26, *) {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            if interactive {
                self.glassEffect(.regular.tint(tint ?? .white).interactive(true), in: shape)
            } else if let tint {
                self.glassEffect(.regular.tint(tint), in: shape)
            } else {
                self.glassEffect(.regular, in: shape)
            }
        } else {
            modifier(FallbackPlate(cornerRadius: cornerRadius, tint: tint ?? .white))
        }
        #else
        modifier(FallbackPlate(cornerRadius: cornerRadius, tint: tint ?? .white))
        #endif
    }
}

struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if EYELINE_LIQUID_GLASS
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing, content: content)
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

struct SpringPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SpringPressBody(configuration: configuration)
    }

    private struct SpringPressBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.94 : (hovering ? 1.04 : 1))
                .animation(.spring(response: 0.35, dampingFraction: 0.82), value: pressKey)
                .onHover { hovering = $0 }
        }

        private var pressKey: String {
            "\(configuration.isPressed)-\(hovering)"
        }
    }
}

struct EyelineIconButton: View {
    var systemName: String
    var help: String
    var action: () -> Void

    var body: some View {
        #if EYELINE_LIQUID_GLASS
        if #available(macOS 26, *) {
            Button(action: action) {
                image
            }
            .buttonStyle(.glass)
            .help(help)
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }

    private var image: some View {
        Image(systemName: systemName)
            .font(.system(size: 12, weight: .semibold))
            .frame(width: 28, height: 28)
            .contentShape(Circle())
    }

    private var fallback: some View {
        Button(action: action) {
            image
                .background {
                    Circle().fill(.ultraThinMaterial)
                    Circle().strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.7), .white.opacity(0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
                }
        }
        .buttonStyle(SpringPressStyle())
        .help(help)
    }
}

struct EyelineProminentButton: View {
    var title: String
    var systemName: String
    var action: () -> Void

    var body: some View {
        #if EYELINE_LIQUID_GLASS
        if #available(macOS 26, *) {
            Button(action: action) {
                label
            }
            .buttonStyle(.glassProminent)
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }

    private var label: some View {
        Label(title, systemImage: systemName)
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 4)
    }

    private var fallback: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}

struct HUDBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .hudWindow
        nsView.blendingMode = .behindWindow
        nsView.state = .active
    }
}

enum EyelineTint {
    static let copper = Color(red: 0.86, green: 0.45, blue: 0.22)
    static let ink = Color(red: 0.08, green: 0.08, blue: 0.09)
}

enum CaptureVisibility {
    /// Screenshots and screen recording can see the windows only when this is set.
    /// Normal launches stay hidden from capture.
    static var allowsCapture: Bool {
        ProcessInfo.processInfo.environment["EYELINE_CAPTURE_VISIBLE"] == "1"
    }

    static var sharingType: NSWindow.SharingType {
        if allowsCapture { return .readOnly }
        let hide = MainActor.assumeIsolated { AppModel.shared.settings.hideFromCapture }
        return hide ? .none : .readOnly
    }

    static func apply(to window: NSWindow) {
        window.sharingType = sharingType
    }

    static func applyToAllWindows() {
        for window in NSApp.windows {
            window.sharingType = sharingType
        }
    }
}

struct CaptureShield: NSViewRepresentable {
    var role: String

    func makeNSView(context: Context) -> ShieldView {
        let view = ShieldView()
        view.role = role
        return view
    }

    func updateNSView(_ nsView: ShieldView, context: Context) {
        nsView.role = role
        nsView.apply()
    }
}

final class ShieldView: NSView {
    var role: String = ""

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        apply()
    }

    func apply() {
        guard let window else { return }
        CaptureVisibility.apply(to: window)
        if !role.isEmpty {
            window.identifier = NSUserInterfaceItemIdentifier("eyeline.\(role)")
        }
    }
}
