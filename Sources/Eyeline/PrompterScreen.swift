import AppKit
import EyelineCore
import SwiftUI

struct PrompterScreen: View {
    private var model: AppModel { AppModel.shared }

    var body: some View {
        let session = model.session
        let settings = model.settings
        let parsed = session.currentParse()
        let shape = panelShape(session)
        GeometryReader { geo in
        ZStack(alignment: .top) {
            background(settings: settings, session: session, shape: shape)
            scriptLayer(parsed: parsed, settings: settings, session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .opacity(session.phase == .live ? 1 : 0)
            if let value = session.countdownValue {
                countdown(value)
                    .transition(.scale(scale: 0.86).combined(with: .opacity))
            }
            if settings.voiceEnabled, session.phase == .live {
                VoiceBeam(level: session.voiceLevel, color: settings.beamColor.color)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
            }
            if let hint = session.silenceHint, session.phase == .live {
                silenceHint(hint)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, session.readingInset + 8)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if session.hovering, session.phase == .live {
                controls(settings: settings, session: session)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 22)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        .clipShape(shape)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: session.hovering)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: session.countdownValue)
        .transaction { transaction in
            // The tour captures settled states. Leaving SwiftUI transitions at their
            // insertion opacity hid the countdown and the hover controls on CI.
            if TourDriver.shared.active {
                transaction.disablesAnimations = true
            }
        }
        .preference(key: ViewportKey.self, value: geo.size)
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
                .frame(height: 22)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 36)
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
            Text(line.text)
                .font(.system(size: settings.textSize * 0.62, weight: .semibold))
                .foregroundStyle(color.opacity(0.72))
                .multilineTextAlignment(textAlignment)
                .frame(width: width, alignment: frameAlignment)
                .reportCue(line)
        case .text:
            Text(line.text)
                .font(.system(size: settings.textSize, weight: .medium))
                .foregroundStyle(color)
                .multilineTextAlignment(textAlignment)
                .lineSpacing(settings.textSize * 0.18)
                .frame(width: width, alignment: frameAlignment)
                .reportCue(line)
        }
    }

    private var frameAlignment: Alignment {
        settings.alignment == .center ? .center : .leading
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
