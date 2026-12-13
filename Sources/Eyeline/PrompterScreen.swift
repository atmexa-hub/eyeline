import AppKit
import EyelineCore
import SwiftUI

struct RowMetric: Equatable, Identifiable {
    var id: Int
    var top: Double
    var height: Double
    var text: String
}

struct PrompterScreen: View {
    private var model: AppModel { AppModel.shared }
    @State private var barVisible = false
    @State private var hideBar: Task<Void, Never>?
    @State private var quickOpen = false
    @State private var presetName = ""

    var body: some View {
        let session = model.session
        let _ = session.paintGeneration
        let settings = model.settings
        GeometryReader { geo in
            let shape = panelShape(session, size: geo.size)
            ZStack {
                if session.collapsed {
                    collapsedTab(settings: settings)
                } else {
                    livePanel(settings: settings, session: session, size: geo.size, shape: shape)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(shape)
        }
        .onAppear {
            if model.session.chromeHot || model.session.hovering {
                revealBar(true)
            }
        }
        .onChange(of: model.session.chromeHot) { _, hot in
            revealBar(hot || quickOpen)
        }
        .onChange(of: model.session.phase) { _, phase in
            if phase != .live {
                barVisible = false
                quickOpen = false
                model.session.quickSettingsOpen = false
            }
        }
    }

    private func revealBar(_ show: Bool) {
        hideBar?.cancel()
        if show {
            withAnimation(.easeOut(duration: 0.22)) { barVisible = true }
            return
        }
        hideBar = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.35)) {
                barVisible = false
                quickOpen = false
                model.session.quickSettingsOpen = false
            }
        }
    }

    private func livePanel(
        settings: PrompterSettings,
        session: PrompterSession,
        size: CGSize,
        shape: UnevenRoundedRectangle
    ) -> some View {
        let metrics = settings.layoutMetrics(containerWidth: size.width, viewportHeight: size.height)
        let parsed = session.currentParse()
        let seeds = parsed.lines.compactMap { line -> String? in
            switch line.kind {
            case .text, .heading: return line.text
            case .blank, .divider: return nil
            }
        }
        let fitted = TextLayout.unifiedFontSize(lines: seeds, metrics: metrics)
        var locked = metrics
        locked.fontSize = fitted
        locked.autoFit = false
        let probe = TextLayout.layout(text: "Eyeline", metrics: locked)
        let placement = TextLayout.placeGuide(
            viewport: size.height,
            lineHeight: max(probe.lineHeight, 1),
            fadeAmount: settings.fadeAmount,
            visibleLines: settings.visibleLines
        )
        let token = layoutToken(session: session, settings: settings, width: size.width, height: size.height, band: placement.bandTop, fitted: fitted)
        return ZStack {
            background(settings: settings, session: session, shape: shape)
                .contentShape(shape)
                .gesture(windowDrag)
            innerGlow(size: size, level: session.glowLevel, color: settings.glow.color.color, intensity: settings.glowIntensity)
                .allowsHitTesting(false)
            ZStack(alignment: .top) {
                scriptLayer(
                    parsed: parsed,
                    settings: settings,
                    session: session,
                    metrics: locked,
                    bandTop: placement.bandTop,
                    token: token
                )
                .frame(width: size.width, height: size.height, alignment: .top)
                .offset(y: CGFloat(-session.scroll.displayOffset))
                if settings.highlight != .none, session.phase == .live {
                    readingBand(settings: settings, placement: placement, contentWidth: probe.contentWidth)
                        .allowsHitTesting(false)
                }
                if settings.highlight == .word, session.phase == .live {
                    wordMark(settings: settings, session: session, metrics: locked, placement: placement)
                        .allowsHitTesting(false)
                }
                if settings.showGuide, session.phase == .live {
                    guide(placement: placement, color: settings.glow.color.color)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .scaleEffect(x: settings.mirrorText ? -1 : 1, y: settings.flipVertical ? -1 : 1, anchor: .center)
            .mask(fadeMask(size: size, placement: placement, readDim: settings.readDim))
            .opacity(session.phase == .live ? 1 : 0)
            .allowsHitTesting(false)
            if let hint = session.silenceHint, session.phase == .live {
                silenceHint(hint)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, placement.bandTop + probe.lineHeight + 8)
            }
            markerProbe(session: session, placement: placement)
                .allowsHitTesting(false)
            if let value = session.countdownValue {
                countdown(value)
                    .allowsHitTesting(false)
            }
            if session.dockMagnet {
                shape.strokeBorder(settings.glow.color.color.opacity(0.85), lineWidth: 2)
                    .allowsHitTesting(false)
            }
            if session.phase == .live {
                hoverChrome(settings: settings, session: session, size: size, placement: placement)
            }
            Text(" ")
                .frame(width: 120, height: 28)
                .contentShape(Rectangle())
                .accessibilityIdentifier("eyeline.panelBottom")
                .accessibilityLabel("prompter bottom")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 10)
            if session.chromeHot || barVisible, session.phase == .live {
                grips(floating: settings.floating)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            publishLayout(session: session, probe: probe, placement: placement, viewport: size.height)
        }
        .onChange(of: token) { _, _ in
            publishLayout(session: session, probe: probe, placement: placement, viewport: size.height)
        }
    }

    private func publishLayout(session: PrompterSession, probe: LayoutResult, placement: GuidePlacement, viewport: Double) {
        if abs(session.readingInset - placement.bandTop) > 0.4 {
            session.readingInset = placement.bandTop
        }
        if abs(session.renderFontSize - probe.fontSize) > 0.2 {
            session.renderFontSize = probe.fontSize
        }
        if abs(session.renderLineHeight - probe.lineHeight) > 0.2 {
            session.renderLineHeight = probe.lineHeight
        }
        if abs(session.renderMargin - probe.margin) > 0.2 {
            session.renderMargin = probe.margin
        }
        if abs(session.renderContentWidth - probe.contentWidth) > 0.2 {
            session.renderContentWidth = probe.contentWidth
        }
        if abs(session.viewportHeight - viewport) > 0.5 {
            session.viewportHeight = viewport
        }
    }

    private var windowDrag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { _ in
                PrompterController.shared.dragFromBackground(mouse: NSEvent.mouseLocation)
            }
            .onEnded { _ in
                PrompterController.shared.endBackgroundDrag()
            }
    }

    private func panelShape(_ session: PrompterSession, size: CGSize) -> UnevenRoundedRectangle {
        let top = session.collapsed ? size.height / 2 : CGFloat(session.topRadius)
        let bottom = session.collapsed ? size.height / 2 : CGFloat(session.bottomRadius)
        return UnevenRoundedRectangle(
            topLeadingRadius: top,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: top,
            style: .continuous
        )
    }

    @ViewBuilder
    private func background(settings: PrompterSettings, session: PrompterSession, shape: UnevenRoundedRectangle) -> some View {
        let fill = settings.panelFill.color.opacity(settings.panelOpacity)
        if settings.floating, session.phase == .live {
            ZStack {
                floatingGlass(shape)
                shape.fill(fill.opacity(0.72))
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.55), .white.opacity(0.08), .white.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
        } else {
            shape.fill(fill)
        }
    }

    @ViewBuilder
    private func floatingGlass(_ shape: UnevenRoundedRectangle) -> some View {
        #if EYELINE_LIQUID_GLASS
        if #available(macOS 26, *) {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            HUDBackground().clipShape(shape)
        }
        #else
        HUDBackground().clipShape(shape)
        #endif
    }

    private func innerGlow(size: CGSize, level: Double, color: Color, intensity: Double) -> some View {
        let amount = min(max(level, 0), 1) * min(max(intensity, 0), 1)
        return ZStack {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: color.opacity(0.05 * amount), location: 0.38),
                    .init(color: color.opacity(0.38 * amount), location: 0.74),
                    .init(color: color.opacity(0.92 * amount), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            Ellipse()
                .fill(color.opacity(0.65 * amount))
                .frame(width: max(40, size.width * 0.62), height: 28 + 78 * amount)
                .blur(radius: 16)
                .offset(y: size.height * 0.36)
            Capsule()
                .fill(color.opacity(0.35 + 0.6 * amount))
                .frame(width: 28 + amount * size.width * 0.28, height: 4)
                .offset(y: size.height * 0.42)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func scriptLayer(
        parsed: ParsedScript,
        settings: PrompterSettings,
        session: PrompterSession,
        metrics: LayoutMetrics,
        bandTop: Double,
        token: Int
    ) -> some View {
        ScriptCanvas(
            token: token,
            lines: parsed.lines,
            settings: settings,
            metrics: metrics,
            readingInset: bandTop
        )
        .transaction { $0.disablesAnimations = true }
        .onPreferenceChange(RowKey.self) { rows in
            if rows != session.rowMetrics {
                session.rowMetrics = rows
            }
        }
        .onPreferenceChange(ContentHeightKey.self) { height in
            guard height > 1 else { return }
            if abs(session.scroll.contentHeight - height) > 0.5 {
                session.scroll.contentHeight = height
            }
        }
        .onPreferenceChange(LinePositionsKey.self) { positions in
            var mapped: [Int: Double] = [:]
            mapped.reserveCapacity(positions.count)
            for (key, value) in positions {
                mapped[key] = Double(value)
            }
            session.updatePositions(mapped)
        }
    }

    private func readingBand(settings: PrompterSettings, placement: GuidePlacement, contentWidth: Double) -> some View {
        let tint = settings.highlight == .none ? Color.clear : settings.highlightTint.color.opacity(0.22)
        return RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(tint)
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(settings.glow.color.color.opacity(0.28), lineWidth: 0.6)
            }
            .frame(width: max(contentWidth, 1), height: max(placement.bandHeight, 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, placement.bandTop)
    }

    private func wordMark(
        settings: PrompterSettings,
        session: PrompterSession,
        metrics: LayoutMetrics,
        placement: GuidePlacement
    ) -> some View {
        let match = currentWord(session: session, metrics: metrics, placement: placement)
        return RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(settings.glow.color.color.opacity(0.34))
            .frame(width: max(match.width, 8), height: max(placement.bandHeight * 0.72, 8))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, match.x)
            .padding(.top, placement.bandTop + placement.bandHeight * 0.14)
            .opacity(match.width > 0 ? 1 : 0)
    }

    private func currentWord(session: PrompterSession, metrics: LayoutMetrics, placement: GuidePlacement) -> (x: Double, width: Double) {
        guard !session.rowMetrics.isEmpty else { return (session.renderMargin, 0) }
        let offset = session.scroll.displayOffset
        var bestIndex = 0
        var bestDistance = Double.greatestFiniteMagnitude
        let bandMid = placement.bandTop + placement.bandHeight * 0.5
        for (index, row) in session.rowMetrics.enumerated() {
            let mid = row.top - offset + row.height * 0.5
            let distance = abs(mid - bandMid)
            if distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }
        let row = session.rowMetrics[bestIndex]
        let spans = TextLayout.wordSpans(
            in: row.text,
            fontSize: session.renderFontSize,
            letterSpacing: metrics.letterSpacing,
            factor: metrics.widthFactor
        )
        guard !spans.isEmpty else { return (session.renderMargin, 0) }
        let top = row.top - offset
        let progress = min(max((placement.bandTop + row.height * 0.35 - top) / max(row.height, 1), 0), 0.999)
        let index = TextLayout.wordIndex(spans: spans, progress: progress)
        let span = spans[index]
        let measured = TextLayout.lineWidth(row.text, fontSize: session.renderFontSize, letterSpacing: metrics.letterSpacing, factor: metrics.widthFactor)
        let leading: Double
        if model.settings.alignment == .center {
            leading = session.renderMargin + max(0, session.renderContentWidth - measured) / 2
        } else {
            leading = session.renderMargin
        }
        return (leading + span.x, span.width)
    }

    private func guide(placement: GuidePlacement, color: Color) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(color.opacity(0.85))
            Circle().fill(color).frame(width: 5, height: 5)
            Capsule().fill(color.opacity(0.85))
        }
        .frame(height: 5)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, max(0, placement.guide - 2.5))
    }

    private func fadeMask(size: CGSize, placement: GuidePlacement, readDim: Double) -> some View {
        let height = max(size.height, 1)
        func location(_ y: Double) -> CGFloat {
            CGFloat(min(max(y / height, 0), 1))
        }
        let dim = 1 - min(max(readDim, 0), 0.85)
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(dim), location: location(placement.fadeTop)),
                .init(color: .black, location: location(placement.bandTop)),
                .init(color: .black, location: location(placement.bandTop + placement.bandHeight)),
                .init(color: .black.opacity(0.92), location: location(height - placement.fadeBottom)),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func grips(floating: Bool) -> some View {
        ZStack {
            Capsule()
                .fill(.white.opacity(0.42))
                .frame(width: 34, height: 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 5)
            Capsule()
                .fill(.white.opacity(0.42))
                .frame(width: 3, height: 26)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, 4)
            Capsule()
                .fill(.white.opacity(0.42))
                .frame(width: 3, height: 26)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, 4)
            if floating {
                Capsule()
                    .fill(.white.opacity(0.42))
                    .frame(width: 34, height: 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 5)
            }
        }
    }

    private func layoutToken(
        session: PrompterSession,
        settings: PrompterSettings,
        width: CGFloat,
        height: CGFloat,
        band: Double,
        fitted: Double
    ) -> Int {
        var hasher = Hasher()
        hasher.combine(session.layoutGeneration)
        hasher.combine(settings.textSize)
        hasher.combine(settings.font.rawValue)
        hasher.combine(settings.weight.rawValue)
        hasher.combine(settings.lineSpacing)
        hasher.combine(settings.letterSpacing)
        hasher.combine(settings.margin)
        hasher.combine(settings.alignment.rawValue)
        hasher.combine(settings.mirrorText)
        hasher.combine(settings.flipVertical)
        hasher.combine(settings.autoFit)
        hasher.combine(settings.largerText)
        hasher.combine(settings.textColor.red)
        hasher.combine(settings.textColor.green)
        hasher.combine(settings.textColor.blue)
        hasher.combine(settings.visibleLines)
        hasher.combine(Int(width.rounded()))
        hasher.combine(Int(height.rounded()))
        hasher.combine(Int(band.rounded()))
        hasher.combine(Int(fitted.rounded()))
        return hasher.finalize()
    }

    private func markerProbe(session: PrompterSession, placement: GuidePlacement) -> some View {
        let label = markerText(session: session, placement: placement)
        return Text(label.isEmpty ? "pending" : label)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("eyeline.markerLine")
            .accessibilityLabel(label.isEmpty ? "pending" : label)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
    }

    private func markerText(session: PrompterSession, placement: GuidePlacement) -> String {
        let guide = placement.bandTop + placement.bandHeight * 0.45
        let offset = session.scroll.displayOffset
        var best = ""
        var bestDistance = Double.greatestFiniteMagnitude
        for row in session.rowMetrics where !row.text.isEmpty {
            let mid = row.top - offset + row.height * 0.5
            let distance = abs(mid - guide)
            if distance < bestDistance {
                bestDistance = distance
                best = row.text
            }
        }
        if session.rowMetrics.isEmpty { return "" }
        return best
    }

    private func countdown(_ value: Int) -> some View {
        Text("\(value)")
            .font(.system(size: 92, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.35))
    }

    private func hoverChrome(
        settings: PrompterSettings,
        session: PrompterSession,
        size: CGSize,
        placement: GuidePlacement
    ) -> some View {
        let room = max(72, size.height - placement.bandTop - placement.bandHeight - 52)
        return VStack(spacing: 8) {
            Spacer(minLength: 0)
            if session.quickSettingsOpen {
                QuickSettingsCard(presetName: $presetName)
                    .frame(maxWidth: min(size.width - 24, 360), maxHeight: min(room, 280))
                    .padding(.bottom, 52)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.28), value: quickOpen)
    }

    private func controlBar(session: PrompterSession) -> some View {
        HStack(spacing: 4) {
            StageButton(
                systemName: session.latchedPause ? "play.fill" : "pause.fill",
                help: session.latchedPause ? "Play" : "Pause"
            ) {
                session.pauseOrResume()
            }
            StageButton(systemName: "arrow.counterclockwise", help: "Restart from the top") {
                session.restart()
            }
            StageButton(systemName: "slider.horizontal.3", help: "Quick Settings") {
                quickOpen.toggle()
                session.quickSettingsOpen = quickOpen
                if quickOpen { revealBar(true) }
            }
            StageButton(systemName: "rectangle.topthird.inset.filled", help: "Dock under camera") {
                model.settings.floating = false
            }
            .disabled(!model.settings.floating)
            StageButton(systemName: "xmark", help: "Stop and close") {
                quickOpen = false
                session.quickSettingsOpen = false
                session.stop()
            }
        }
    }

    private func collapsedTab(settings: PrompterSettings) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(settings.glow.color.color)
                .frame(width: 6, height: 6)
            Text("Eyeline")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            model.session.expand()
        }
        .help("Show the prompter")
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
        .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 18)
    }
}

private struct QuickSettingsCard: View {
    @Binding var presetName: String
    private var model: AppModel { AppModel.shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                stepRow("Speed", value: "\(Int(model.settings.speed.rounded()))") {
                    model.session.slower()
                } up: {
                    model.session.faster()
                }
                Slider(value: Binding(
                    get: { model.settings.speed },
                    set: { model.settings.speed = SpeedSteps.nearest($0) }
                ), in: 8...128)
                stepRow("Text", value: "\(Int(model.settings.textSize.rounded()))") {
                    model.settings.textSize = max(16, model.settings.textSize - 2)
                } up: {
                    model.settings.textSize = min(96, model.settings.textSize + 2)
                }
                stepRow("Width", value: "\(Int(model.settings.width.rounded()))") {
                    model.settings.width = max(180, model.settings.width - 40)
                } up: {
                    model.settings.width = min(1800, model.settings.width + 40)
                }
                HStack(spacing: 6) {
                    ForEach([("S", 460.0, 200.0), ("M", 680.0, 300.0), ("L", 1040.0, 460.0)], id: \.0) { item in
                        Button(item.0) {
                            model.settings.width = item.1
                            model.settings.height = item.2
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                Text("Look")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                swatches("Text", colors: [.paper, .mist, .amber, .lens], selection: model.binding(\.textColor))
                swatches("Highlight", colors: [.paper, .amber, .lens, GlowPalette.copper.color], selection: model.binding(\.highlightTint))
                HStack {
                    Text("Panel")
                        .font(.caption)
                        .foregroundStyle(.white)
                    Slider(value: model.binding(\.panelOpacity), in: 0.45...1)
                }
                swatches("Fill", colors: [PromptColor(red: 0, green: 0, blue: 0), .mist, GlowPalette.harbor.color, GlowPalette.violet.color], selection: model.binding(\.panelFill))
                HStack(spacing: 6) {
                    ForEach(GlowPalette.allCases, id: \.rawValue) { glow in
                        Button {
                            model.settings.glow = glow
                            model.settings.beamColor = glow.color
                        } label: {
                            Circle().fill(glow.color.color).frame(width: 16, height: 16)
                        }
                        .buttonStyle(.plain)
                        .help(glow.title)
                    }
                }
                HStack {
                    Text("Read dim")
                        .font(.caption)
                        .foregroundStyle(.white)
                    Slider(value: model.binding(\.readDim), in: 0...0.85)
                }
                Picker("Font", selection: model.binding(\.font)) {
                    ForEach(PromptFont.allCases, id: \.rawValue) { font in
                        Text(font.title).tag(font)
                    }
                }
                .labelsHidden()
                HStack {
                    Text("Spacing")
                        .font(.caption)
                        .foregroundStyle(.white)
                    Slider(value: model.binding(\.lineSpacing), in: 0.9...2.2)
                }
                Toggle("Voice scroll", isOn: Binding(
                    get: { model.settings.scrollMode == .voice },
                    set: { on in
                        model.settings.scrollMode = on ? .voice : .continuous
                        model.settings.voiceEnabled = on
                    }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                Toggle("Mirror", isOn: model.binding(\.mirrorText))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                Text("Presets")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                HStack {
                    ForEach(LookPreset.builtins, id: \.id) { preset in
                        Button(preset.name) { model.settings.apply(preset) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
                if !model.settings.presets.isEmpty {
                    HStack {
                        ForEach(model.settings.presets) { preset in
                            Button(preset.name) { model.settings.apply(preset) }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                }
                HStack {
                    TextField("Preset name", text: $presetName)
                        .textFieldStyle(.roundedBorder)
                    Button("Save") {
                        let name = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty else { return }
                        model.settings.presets.append(model.settings.capturingLook(named: name))
                        presetName = ""
                    }
                    .disabled(presetName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(12)
        }
        .foregroundStyle(.white)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 0.6)
        }
    }

    private func stepRow(_ title: String, value: String, down: @escaping () -> Void, up: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .frame(width: 52, alignment: .leading)
            Button(action: down) { Image(systemName: "minus") }
                .buttonStyle(.bordered)
                .controlSize(.small)
            Text(value)
                .font(.caption.monospacedDigit())
                .frame(minWidth: 36)
            Button(action: up) { Image(systemName: "plus") }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
    }

    private func swatches(_ title: String, colors: [PromptColor], selection: Binding<PromptColor>) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.white)
                .frame(width: 64, alignment: .leading)
            ForEach(Array(colors.enumerated()), id: \.offset) { _, swatch in
                Button {
                    selection.wrappedValue = swatch
                } label: {
                    Circle()
                        .fill(swatch.color)
                        .frame(width: 16, height: 16)
                        .overlay {
                            Circle().strokeBorder(.white.opacity(selection.wrappedValue == swatch ? 0.9 : 0.2), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct StageButton: View {
    var systemName: String
    var help: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct ScriptCanvas: View {
    var token: Int
    var lines: [ScriptLine]
    var settings: PrompterSettings
    var metrics: LayoutMetrics
    var readingInset: Double

    var body: some View {
        let color = settings.textColor.color
        let alignment: HorizontalAlignment = settings.alignment == .center ? .center : .leading
        let textAlignment: TextAlignment = settings.alignment == .center ? .center : .leading
        let frameAlignment: Alignment = settings.alignment == .center ? .center : .leading
        let probe = TextLayout.layout(text: "Eyeline", metrics: metrics)
        VStack(alignment: alignment, spacing: 0) {
            Color.clear.frame(height: readingInset)
            if lines.contains(where: { $0.kind == .text || $0.kind == .heading }) {
                ForEach(lines) { line in
                    lineBlock(line, color: color, textAlignment: textAlignment, frameAlignment: frameAlignment, probe: probe)
                }
                Text("End")
                    .font(.system(size: max(12, probe.fontSize * 0.38), weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(color.opacity(0.38))
                    .frame(height: probe.lineHeight)
            } else {
                Text("This script is empty.")
                    .font(.system(size: probe.fontSize * 0.62, weight: .medium))
                    .foregroundStyle(color.opacity(0.55))
                    .frame(maxWidth: probe.contentWidth)
                    .padding(.horizontal, probe.margin)
            }
            Color.clear.frame(height: max(probe.lineHeight * 3, 80))
        }
        .frame(maxWidth: .infinity)
        .coordinateSpace(name: "script")
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: ContentHeightKey.self, value: Double(proxy.size.height))
            }
        }
    }

    @ViewBuilder
    private func lineBlock(
        _ line: ScriptLine,
        color: Color,
        textAlignment: TextAlignment,
        frameAlignment: Alignment,
        probe: LayoutResult
    ) -> some View {
        switch line.kind {
        case .blank:
            Color.clear.frame(height: probe.lineHeight * 0.42)
        case .divider:
            Capsule()
                .fill(color.opacity(0.32))
                .frame(width: 36, height: 3)
                .frame(height: probe.lineHeight * 0.8)
                .reportCue(line)
        case .heading:
            wrapped(
                line,
                text: line.text,
                size: probe.fontSize * 0.62,
                weight: .semibold,
                color: color.opacity(0.72),
                textAlignment: textAlignment,
                frameAlignment: frameAlignment,
                lineHeight: probe.lineHeight * 0.78,
                contentWidth: probe.contentWidth,
                margin: probe.margin,
                report: true
            )
        case .text:
            wrapped(
                line,
                text: line.text,
                size: probe.fontSize,
                weight: promptWeight,
                color: color,
                textAlignment: textAlignment,
                frameAlignment: frameAlignment,
                lineHeight: probe.lineHeight,
                contentWidth: probe.contentWidth,
                margin: probe.margin,
                report: true
            )
        }
    }

    private var promptWeight: Font.Weight {
        switch settings.weight {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }

    private func promptFont(size: CGFloat, weight: Font.Weight) -> Font {
        switch settings.font {
        case .sans: .system(size: size, weight: weight)
        case .round: .system(size: size, weight: weight, design: .rounded)
        case .serif: .system(size: size, weight: weight, design: .serif)
        case .mono: .system(size: size, weight: weight, design: .monospaced)
        }
    }

    private func wrapped(
        _ line: ScriptLine,
        text: String,
        size: CGFloat,
        weight: Font.Weight,
        color: Color,
        textAlignment: TextAlignment,
        frameAlignment: Alignment,
        lineHeight: Double,
        contentWidth: Double,
        margin: Double,
        report: Bool
    ) -> some View {
        var lineMetrics = metrics
        lineMetrics.fontSize = Double(size)
        lineMetrics.autoFit = false
        let laid = TextLayout.layout(text: text, metrics: lineMetrics)
        return VStack(alignment: settings.alignment == .center ? .center : .leading, spacing: 0) {
            ForEach(Array(laid.lines.enumerated()), id: \.offset) { index, row in
                Text(TextLayout.displayLine(row))
                    .font(promptFont(size: CGFloat(laid.fontSize), weight: weight))
                    .foregroundStyle(color)
                    .multilineTextAlignment(textAlignment)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .allowsTightening(true)
                    .frame(width: max(laid.contentWidth, 1), height: max(lineHeight, 1), alignment: frameAlignment)
                    .padding(.horizontal, margin)
                    .background {
                        rowReporter(line: line, row: row, reportCue: report && index == 0)
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
    }

    @ViewBuilder
    private func rowReporter(line: ScriptLine, row: String, reportCue: Bool) -> some View {
        GeometryReader { geo in
            Color.clear
                .preference(
                    key: RowKey.self,
                    value: [RowMetric(id: line.id &* 1000 &+ row.hashValue, top: Double(geo.frame(in: .named("script")).minY), height: Double(geo.size.height), text: row)]
                )
                .preference(
                    key: LinePositionsKey.self,
                    value: reportCue && line.cueID == line.id ? [line.id: geo.frame(in: .named("script")).minY] : [:]
                )
        }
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

private struct RowKey: PreferenceKey {
    static let defaultValue: [RowMetric] = []
    static func reduce(value: inout [RowMetric], nextValue: () -> [RowMetric]) {
        value.append(contentsOf: nextValue())
    }
}

private extension View {
    func reportCue(_ line: ScriptLine) -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: LinePositionsKey.self,
                    value: line.cueID == line.id ? [line.id: geo.frame(in: .named("script")).minY] : [:]
                )
            }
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
