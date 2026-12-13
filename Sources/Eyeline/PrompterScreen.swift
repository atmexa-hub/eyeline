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
            let panel = geo.size
            let layout = makeLayout(parsed: parsed, settings: settings, panel: panel, session: session)
            let token = layoutToken(session: session, settings: settings, panel: panel)
            ZStack {
                if session.phase == .collapsed {
                    collapsedTab(shape: shape)
                } else {
                    livePanel(
                        parsed: parsed,
                        settings: settings,
                        session: session,
                        shape: shape,
                        panel: panel,
                        layout: layout,
                        token: token
                    )
                }
            }
            .frame(width: panel.width, height: panel.height)
            .onAppear {
                publish(layout, session: session, panel: panel)
            }
            .onChange(of: token) { _, _ in
                publish(layout, session: session, panel: panel)
            }
        }
    }

    private func makeLayout(
        parsed: ParsedScript,
        settings: PrompterSettings,
        panel: CGSize,
        session: PrompterSession
    ) -> PromptLayout {
        TextLayout.layout(
            lines: parsed.lines,
            settings: settings,
            panelWidth: Double(max(panel.width, 1)),
            panelHeight: Double(max(panel.height, 1)),
            preferredInset: session.readingInset
        )
    }

    private func publish(_ layout: PromptLayout, session: PrompterSession, panel: CGSize) {
        let viewport = Double(panel.height)
        if abs(session.viewportHeight - viewport) > 0.5 {
            session.viewportHeight = viewport
        }
        if abs(session.scroll.contentHeight - layout.height) > 0.5 {
            session.scroll.contentHeight = layout.height
        }
        if abs(session.contentWidth - layout.contentWidth) > 0.5 {
            session.contentWidth = layout.contentWidth
        }
        if session.linePositions != layout.cueY {
            session.updatePositions(layout.cueY)
        }
        if abs(session.readingInset - layout.guide) > 0.5 {
            session.readingInset = layout.guide
        }
    }

    private func livePanel(
        parsed: ParsedScript,
        settings: PrompterSettings,
        session: PrompterSession,
        shape: UnevenRoundedRectangle,
        panel: CGSize,
        layout: PromptLayout,
        token: Int
    ) -> some View {
        let guide = CGFloat(layout.guide)
        let marker = session.scroll.displayOffset + layout.guide
        let active = layout.block(atContentY: marker)
        return ZStack {
            background(settings: settings, session: session, shape: shape)
            InteriorGlow(level: session.glowLevel, color: settings.glowColor.color, intensity: settings.glowIntensity)
            if settings.highlight != .none, let active {
                lineHighlight(active, settings: settings, layout: layout, session: session, panel: panel)
            }
            scriptLayer(layout: layout, settings: settings, session: session, token: token, panel: panel)
                .mask(viewportMask(height: panel.height, guide: guide, lineHeight: CGFloat(layout.lineHeight), settings: settings))
            if settings.showGuide, session.phase == .live {
                Capsule()
                    .fill(.white.opacity(0.32))
                    .frame(width: max(24, CGFloat(layout.contentWidth)), height: 1.5)
                    .position(x: panel.width / 2, y: guide)
                    .allowsHitTesting(false)
            }
            if let hint = session.silenceHint, session.phase == .live {
                silenceHint(hint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, max(guide + 8, 12))
            }
            if session.hovering, session.phase == .live {
                controls(settings: settings, session: session)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 16)
                resizeGrips
            }
        }
        .frame(width: panel.width, height: panel.height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(.white.opacity(settings.floating ? 0.22 : 0.14), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .overlay {
            if let value = session.countdownValue {
                countdown(value)
                    .frame(width: panel.width, height: panel.height)
                    .allowsHitTesting(false)
            }
        }
    }

    private func collapsedTab(shape: UnevenRoundedRectangle) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "eye.fill")
                .font(.system(size: 11, weight: .semibold))
            Text("Eyeline")
                .font(.system(size: 12, weight: .semibold))
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
        }
        .foregroundStyle(.white.opacity(0.92))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(Color.black))
        .overlay {
            shape.strokeBorder(.white.opacity(0.2), lineWidth: 0.8)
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
                shape.fill(Color.black.opacity(0.55))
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

    private func scriptLayer(
        layout: PromptLayout,
        settings: PrompterSettings,
        session: PrompterSession,
        token: Int,
        panel: CGSize
    ) -> some View {
        ScriptCanvas(token: token, layout: layout, settings: settings)
            .equatable()
            .frame(width: panel.width, height: layout.height, alignment: .top)
            .offset(y: CGFloat(-session.scroll.displayOffset))
            .frame(width: panel.width, height: panel.height, alignment: .top)
            .clipped()
            .transaction { $0.disablesAnimations = true }
    }

    private func lineHighlight(
        _ block: PromptBlock,
        settings: PrompterSettings,
        layout: PromptLayout,
        session: PrompterSession,
        panel: CGSize
    ) -> some View {
        let top = CGFloat(block.y - session.scroll.displayOffset)
        let barHeight = max(CGFloat(block.height) * 0.9, 8)
        return ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(settings.textColor.color.opacity(0.13))
                .frame(width: CGFloat(layout.contentWidth), height: barHeight)
                .position(x: panel.width / 2, y: top + CGFloat(block.height) / 2)
            if settings.highlight == .word && (block.role == .text || block.role == .heading) {
                let words = max(block.text.split(separator: " ").count, 1)
                let into = min(max((session.scroll.displayOffset + layout.guide - block.y) / max(block.height, 1), 0), 0.999)
                let index = min(words - 1, Int(into * Double(words)))
                let span = CGFloat(layout.contentWidth) / CGFloat(words)
                let left = (panel.width - CGFloat(layout.contentWidth)) / 2
                let rawCenter = left + (CGFloat(index) + 0.5) * span
                let center = settings.mirrorText ? panel.width - rawCenter : rawCenter
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(settings.textColor.color.opacity(0.28))
                    .frame(width: max(span * 0.86, 12), height: barHeight * 0.72)
                    .position(x: center, y: top + CGFloat(block.height) / 2)
            }
        }
        .frame(width: panel.width, height: panel.height)
        .allowsHitTesting(false)
    }

    private func viewportMask(height: CGFloat, guide: CGFloat, lineHeight: CGFloat, settings: PrompterSettings) -> some View {
        let fade = CGFloat(min(max(settings.fade, 0), 1))
        let topFade = fade * min(72, height * 0.22)
        let bottomFade = fade * min(96, height * 0.30)
        let dim = min(max(settings.readDim, 0), 1)
        let h = max(height, 1)
        let faded = Color.black.opacity(dim)
        let clear = Color.black.opacity(0)
        var stops: [Gradient.Stop] = []
        func add(_ y: CGFloat, _ color: Color) {
            let location = min(max(y / h, 0), 1)
            if let last = stops.last, abs(last.location - location) < 0.001 { return }
            stops.append(.init(color: color, location: location))
        }
        if settings.visibleLines > 0 {
            let band = max(lineHeight * 1.2, CGFloat(settings.visibleLines) * lineHeight)
            add(0, clear)
            add(max(0, guide - band * 0.25), faded)
            add(guide, .black)
            add(min(h, guide + band * 0.75), .black)
            add(h, clear)
        } else {
            add(0, fade > 0.02 ? clear : faded)
            add(topFade, faded)
            add(max(topFade + 1, guide - 1), faded)
            add(guide, .black)
            add(max(guide + 1, h - bottomFade), .black)
            add(h, fade > 0.02 ? clear : .black)
        }
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var resizeGrips: some View {
        ZStack {
            Capsule()
                .fill(.white.opacity(0.55))
                .frame(width: 4, height: 36)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, 5)
            Capsule()
                .fill(.white.opacity(0.55))
                .frame(width: 4, height: 36)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, 5)
            Capsule()
                .fill(.white.opacity(0.7))
                .frame(width: 46, height: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 6)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func layoutToken(session: PrompterSession, settings: PrompterSettings, panel: CGSize) -> Int {
        var hasher = Hasher()
        hasher.combine(session.layoutGeneration)
        hasher.combine(settings.textSize)
        hasher.combine(settings.font.rawValue)
        hasher.combine(settings.weight.rawValue)
        hasher.combine(settings.lineSpacing)
        hasher.combine(settings.letterSpacing)
        hasher.combine(settings.alignment)
        hasher.combine(settings.margin)
        hasher.combine(settings.mirrorText)
        hasher.combine(settings.flipText)
        hasher.combine(settings.autoFitText)
        hasher.combine(settings.largerText)
        hasher.combine(settings.fade)
        hasher.combine(settings.visibleLines)
        hasher.combine(settings.textColor.red)
        hasher.combine(settings.textColor.green)
        hasher.combine(settings.textColor.blue)
        hasher.combine(Int(panel.width.rounded()))
        hasher.combine(Int(panel.height.rounded()))
        hasher.combine(Int(session.readingInset.rounded()))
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
                    EyelineIconButton(systemName: "chevron.down", help: "Collapse to the notch") {
                        session.collapse()
                    }
                    EyelineIconButton(
                        systemName: settings.floating ? "rectangle.topthird.inset.filled" : "macwindow",
                        help: settings.floating ? "Dock under the notch" : "Detach into a window"
                    ) {
                        model.settings.floating.toggle()
                    }
                    EyelineIconButton(systemName: "xmark", help: "Close") { session.stop() }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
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

struct ScriptCanvas: View, @MainActor Equatable {
    var token: Int
    var layout: PromptLayout
    var settings: PrompterSettings

    static func == (lhs: ScriptCanvas, rhs: ScriptCanvas) -> Bool {
        lhs.token == rhs.token
    }

    var body: some View {
        let leading = CGFloat(layout.blocks.first?.y ?? layout.guide)
        let tailStart = layout.blocks.last.map { $0.y + $0.height } ?? leading
        let trailing = CGFloat(max(0, layout.height - tailStart))
        VStack(spacing: 0) {
            Color.clear.frame(height: leading)
            ForEach(layout.blocks) { block in
                blockView(block)
                    .frame(width: CGFloat(layout.contentWidth), height: CGFloat(block.height))
            }
            Color.clear.frame(height: trailing)
        }
        .frame(width: CGFloat(layout.contentWidth))
        .frame(maxWidth: .infinity, alignment: .center)
        .scaleEffect(x: settings.mirrorText ? -1 : 1, y: settings.flipText ? -1 : 1)
    }

    @ViewBuilder
    private func blockView(_ block: PromptBlock) -> some View {
        switch block.role {
        case .blank:
            Color.clear
        case .divider:
            Capsule()
                .fill(settings.textColor.color.opacity(0.28))
                .frame(width: 42, height: 3)
        case .ending:
            Text(block.text)
                .font(promptFont(size: layout.fontSize * 0.4, weight: .semibold, design: settings.font))
                .tracking(1.4)
                .foregroundStyle(settings.textColor.color.opacity(0.38))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
        case .heading, .text:
            let heading = block.role == .heading
            Text(block.text)
                .font(promptFont(
                    size: heading ? layout.fontSize * 0.72 : layout.fontSize,
                    weight: heading ? .semibold : settings.weight,
                    design: settings.font
                ))
                .tracking(settings.letterSpacing)
                .foregroundStyle(settings.textColor.color.opacity(heading ? 0.76 : 1))
                .multilineTextAlignment(textAlignment)
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
        }
    }

    private var frameAlignment: Alignment {
        settings.alignment == .center ? .center : .leading
    }

    private var textAlignment: TextAlignment {
        settings.alignment == .center ? .center : .leading
    }
}

struct InteriorGlow: View {
    var level: Double
    var color: Color
    var intensity: Double

    var body: some View {
        let amount = min(max(level, 0), 1) * min(max(intensity, 0), 1)
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: [color.opacity(0), color.opacity(0.55 * amount)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [color.opacity(0.95), color.opacity(0.28), color.opacity(0)],
                            center: .center,
                            startRadius: 4,
                            endRadius: max(geo.size.width * 0.48, 40)
                        )
                    )
                    .frame(width: geo.size.width * 1.05, height: geo.size.height * (0.34 + 0.42 * amount))
                    .blur(radius: 28)
                    .offset(y: geo.size.height * 0.12)
            }
            .opacity(amount < 0.015 ? 0 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private func promptFont(size: CGFloat, weight: PromptWeight, design: PromptFont) -> Font {
    let resolved: Font.Weight
    switch weight {
    case .regular: resolved = .regular
    case .medium: resolved = .medium
    case .semibold: resolved = .semibold
    case .bold: resolved = .bold
    }
    let family: Font.Design
    switch design {
    case .system: family = .default
    case .rounded: family = .rounded
    case .serif: family = .serif
    case .mono: family = .monospaced
    }
    return .system(size: size, weight: resolved, design: family)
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
