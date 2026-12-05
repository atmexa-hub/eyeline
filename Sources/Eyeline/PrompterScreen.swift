import AppKit
import EyelineCore
import SwiftUI

struct PrompterScreen: View {
    private var model: AppModel { AppModel.shared }

    var body: some View {
        let session = model.session
        let _ = session.paintGeneration
        let settings = model.settings
        let parsed = session.currentParse()
        let shape = panelShape(session)
        GeometryReader { geo in
            let panel = panelSize(in: geo.size, session: session)
            ZStack(alignment: .top) {
                SpeakingGlow(level: session.glowLevel, panelWidth: panel.width, panelHeight: panel.height)
                VStack(spacing: 0) {
                    panelLayers(parsed: parsed, settings: settings, session: session, shape: shape, panel: panel)
                    Spacer(minLength: 0)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .preference(key: ViewportKey.self, value: panel)
        }
        .onPreferenceChange(ViewportKey.self) { size in
            guard size.width > 1, size.height > 1 else { return }
            if abs(session.viewportHeight - Double(size.height)) > 0.5 {
                session.viewportHeight = Double(size.height)
            }
            if abs(session.contentWidth - Double(size.width)) > 0.5 {
                session.contentWidth = Double(size.width)
            }
        }
    }

    private func panelSize(in container: CGSize, session: PrompterSession) -> CGSize {
        let storedWidth = CGFloat(session.panelWidth)
        let storedHeight = CGFloat(session.panelHeight)
        guard storedWidth > 1, storedHeight > 1 else { return container }
        return CGSize(
            width: min(storedWidth, container.width),
            height: min(storedHeight, container.height)
        )
    }

    private func panelLayers(
        parsed: ParsedScript,
        settings: PrompterSettings,
        session: PrompterSession,
        shape: UnevenRoundedRectangle,
        panel: CGSize
    ) -> some View {
        ZStack(alignment: .top) {
            background(settings: settings, session: session, shape: shape)
            scriptLayer(parsed: parsed, settings: settings, session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .opacity(session.phase == .live ? 1 : 0)
            if let hint = session.silenceHint, session.phase == .live {
                silenceHint(hint)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, session.readingInset + 8)
            }
            if settings.voiceEnabled, session.phase == .live, session.glowLevel > 0.02 {
                VoiceBeam(level: session.glowLevel, color: settings.beamColor.color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
            }
            if session.hovering, session.phase == .live {
                controls(settings: settings, session: session)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 18)
            }
        }
        .frame(width: panel.width, height: panel.height, alignment: .top)
        .clipShape(shape)
        .overlay {
            if let value = session.countdownValue {
                countdown(value)
                    .frame(width: panel.width, height: panel.height)
                    .allowsHitTesting(false)
            }
        }
    }

    private func panelShape(_ session: PrompterSession) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: CGFloat(session.topRadius),
            bottomLeadingRadius: CGFloat(session.bottomRadius),
            bottomTrailingRadius: CGFloat(session.bottomRadius),
            topTrailingRadius: CGFloat(session.topRadius),
            style: .continuous
        )
    }

    @ViewBuilder
    private func background(settings: PrompterSettings, session: PrompterSession, shape: UnevenRoundedRectangle) -> some View {
        if settings.floating, session.phase == .live {
            ZStack {
                floatingGlass(shape)
                shape.fill(Color.black.opacity(0.38))
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.55), .white.opacity(0.08), .white.opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
            }
        } else {
            shape.fill(Color.black)
        }
    }

    @ViewBuilder
    private func floatingGlass(_ shape: UnevenRoundedRectangle) -> some View {
        #if EYELINE_LIQUID_GLASS
        if #available(macOS 26, *) {
            Color.clear
                .glassEffect(.regular, in: shape)
        } else {
            HUDBackground().clipShape(shape)
        }
        #else
        HUDBackground().clipShape(shape)
        #endif
    }

    private func scriptLayer(parsed: ParsedScript, settings: PrompterSettings, session: PrompterSession) -> some View {
        let token = layoutToken(session: session, settings: settings)
        return ScriptCanvas(
            token: token,
            lines: parsed.lines,
            settings: settings,
            readingInset: session.readingInset,
            viewportHeight: session.viewportHeight,
            contentWidth: session.contentWidth
        )
        .equatable()
        .offset(y: CGFloat(-session.scroll.displayOffset))
        .transaction { $0.disablesAnimations = true }
        .mask(edgeFade)
        .onPreferenceChange(LinePositionsKey.self) { positions in
            var mapped: [Int: Double] = [:]
            mapped.reserveCapacity(positions.count)
            for (key, value) in positions {
                mapped[key] = Double(value)
            }
            session.updatePositions(mapped)
        }
        .onPreferenceChange(ContentHeightKey.self) { height in
            guard height > 1 else { return }
            if abs(session.scroll.contentHeight - height) > 0.5 {
                session.scroll.contentHeight = height
            }
        }
    }

    private var edgeFade: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: 36)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 72)
        }
    }

    private func layoutToken(session: PrompterSession, settings: PrompterSettings) -> Int {
        var hasher = Hasher()
        hasher.combine(session.layoutGeneration)
        hasher.combine(settings.textSize)
        hasher.combine(settings.alignment)
        hasher.combine(settings.mirrorText)
        hasher.combine(settings.textColor.red)
        hasher.combine(settings.textColor.green)
        hasher.combine(settings.textColor.blue)
        hasher.combine(Int(session.contentWidth.rounded()))
        hasher.combine(Int(session.viewportHeight.rounded()))
        hasher.combine(Int(session.readingInset.rounded()))
        hasher.combine(settings.floating)
        return hasher.finalize()
    }

    private func countdown(_ value: Int) -> some View {
        Text("\(value)")
            .font(.system(size: 88, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .shadow(color: .white.opacity(0.22), radius: 18)
            .id(value)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func controls(settings: PrompterSettings, session: PrompterSession) -> some View {
        VStack(spacing: 8) {
            GlassGroup(spacing: 8) {
                HStack(spacing: 6) {
                    EyelineIconButton(systemName: "minus", help: "Slower") { session.slower() }
                    Text("\(Int(settings.speed.rounded()))")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(minWidth: 28)
                    EyelineIconButton(systemName: "plus", help: "Faster") { session.faster() }
                    Capsule().fill(.white.opacity(0.18)).frame(width: 1, height: 16)
                    EyelineIconButton(
                        systemName: session.latchedPause ? "play.fill" : "pause.fill",
                        help: session.latchedPause ? "Resume" : "Pause"
                    ) {
                        session.pauseOrResume()
                    }
                    EyelineIconButton(systemName: "xmark", help: "Close") { session.stop() }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            Capsule()
                .fill(.white.opacity(0.38))
                .frame(width: 36, height: 4)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
        }
    }

    private func silenceHint(_ hint: SilenceHint) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "mic.slash")
                .font(.system(size: 12, weight: .semibold))
            Text(hint.message)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(2)
            if hint.offerPrivacy {
                Button("Privacy") { AppModel.shared.openMicrophonePrivacy() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            } else if hint.offerSettings {
                Button("Settings") { AppModel.shared.showSettings() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            Button {
                model.session.silenceHint = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .eyelineGlass(cornerRadius: 14)
        .padding(.horizontal, 24)
    }
}

private struct ScriptCanvas: View, @MainActor Equatable {
    var token: Int
    var lines: [ScriptLine]
    var settings: PrompterSettings
    var readingInset: Double
    var viewportHeight: Double
    var contentWidth: Double

    static func == (lhs: ScriptCanvas, rhs: ScriptCanvas) -> Bool {
        lhs.token == rhs.token
    }

    var body: some View {
        let alignment: HorizontalAlignment = settings.alignment == .center ? .center : .leading
        let textAlignment: TextAlignment = settings.alignment == .center ? .center : .leading
        let color = settings.textColor.color
        let width = max(120, contentWidth - 56)
        VStack(alignment: alignment, spacing: settings.textSize * 0.42) {
            Color.clear.frame(height: readingInset)
            if lines.contains(where: { $0.kind != .blank }) {
                ForEach(lines) { line in
                    lineView(line, color: color, textAlignment: textAlignment, width: width)
                }
                Text("End")
                    .font(.system(size: max(13, settings.textSize * 0.38), weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(color.opacity(0.38))
                    .padding(.top, settings.textSize)
            } else {
                Text("This script is empty.")
                    .font(.system(size: settings.textSize * 0.7, weight: .medium))
                    .foregroundStyle(color.opacity(0.55))
            }
            Color.clear.frame(height: max(0, viewportHeight - readingInset))
        }
        .frame(maxWidth: .infinity)
        .scaleEffect(x: settings.mirrorText ? -1 : 1, y: 1)
        .coordinateSpace(name: "script")
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: ContentHeightKey.self, value: Double(proxy.size.height))
            }
        }
    }

    @ViewBuilder
    private func lineView(_ line: ScriptLine, color: Color, textAlignment: TextAlignment, width: CGFloat) -> some View {
        switch line.kind {
        case .blank:
            Color.clear.frame(height: settings.textSize * 0.35)
        case .divider:
            Capsule()
                .fill(color.opacity(0.28))
                .frame(width: 42, height: 3)
                .padding(.vertical, 6)
                .reportCue(line)
        case .heading:
            wrapped(line.text, width: width, alignment: frameAlignment, textAlignment: textAlignment)
                .font(.system(size: settings.textSize * 0.62, weight: .semibold))
                .foregroundStyle(color.opacity(0.72))
                .reportCue(line)
        case .text:
            wrapped(line.text, width: width, alignment: frameAlignment, textAlignment: textAlignment)
                .font(.system(size: settings.textSize, weight: .medium))
                .foregroundStyle(color)
                .lineSpacing(settings.textSize * 0.18)
                .reportCue(line)
        }
    }

    private var frameAlignment: Alignment {
        settings.alignment == .center ? .center : .leading
    }

    private func wrapped(
        _ text: String,
        width: CGFloat,
        alignment: Alignment,
        textAlignment: TextAlignment
    ) -> some View {
        Text(text)
            .multilineTextAlignment(textAlignment)
            .lineLimit(nil)
            .frame(width: width, alignment: alignment)
    }
}

private struct ViewportKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next.width > 0 { value = next }
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

private struct LinePositionsKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

private extension View {
    @ViewBuilder
    func reportCue(_ line: ScriptLine) -> some View {
        if line.cueID == line.id {
            background {
                GeometryReader { geo in
                    Color.clear.preference(
                        key: LinePositionsKey.self,
                        value: [line.id: geo.frame(in: .named("script")).minY]
                    )
                }
            }
        } else {
            self
        }
    }
}

enum SpeakingGlowLayout {
    static let bleedX: CGFloat = 150

    static func bleedY(panelHeight: CGFloat) -> CGFloat {
        panelHeight * 1.5 + 64
    }

    static func containerFrame(around panel: CGRect) -> CGRect {
        let extraY = bleedY(panelHeight: max(panel.height, 1))
        return CGRect(
            x: panel.minX - bleedX,
            y: panel.minY - extraY,
            width: panel.width + bleedX * 2,
            height: panel.height + extraY
        ).integral
    }
}

private struct SpeakingGlow: View {
    var level: Double
    var panelWidth: CGFloat
    var panelHeight: CGFloat

    private static let magenta = Color(red: 217 / 255, green: 70 / 255, blue: 239 / 255)
    private static let indigo = Color(red: 79 / 255, green: 70 / 255, blue: 229 / 255)
    private static let cyan = Color(red: 6 / 255, green: 182 / 255, blue: 212 / 255)

    var body: some View {
        let amount = min(max(level, 0), 1)
        let hang = panelHeight * (0.2 + 1.2 * amount)
        let shapeHeight = hang + panelHeight * 0.5
        LinearGradient(
            colors: [Self.magenta, Self.indigo, Self.cyan],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: panelWidth + 150, height: max(shapeHeight, 1))
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.22),
                    .init(color: .black.opacity(0.85), location: 0.48),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .blur(radius: 42)
        .opacity(amount < 0.012 ? 0 : amount)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .offset(y: panelHeight - panelHeight * 0.34)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct VoiceBeam: View {
    var level: Double
    var color: Color

    var body: some View {
        let amount = min(max(level, 0), 1)
        ZStack {
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [color.opacity(0.15 + amount * 0.75), color.opacity(0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: 70
                    )
                )
                .frame(width: 70 + amount * 210, height: 24 + amount * 40)
                .blur(radius: 12)
                .offset(y: 12)
            Capsule()
                .fill(color.opacity(0.25 + amount * 0.65))
                .frame(width: 26 + amount * 96, height: 5)
                .overlay {
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.9), .white.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
                }
                .shadow(color: color.opacity(0.35 + amount * 0.5), radius: 8 + amount * 14, y: 0)
                .eyelineGlass(cornerRadius: 4, tint: color)
        }
    }
}

extension PromptColor {
    var color: Color {
        Color(red: red, green: green, blue: blue)
    }

    init(_ color: Color) {
        let converted = NSColor(color).usingColorSpace(.sRGB)
        self.init(
            red: Double(converted?.redComponent ?? 1),
            green: Double(converted?.greenComponent ?? 1),
            blue: Double(converted?.blueComponent ?? 1)
        )
    }
}
