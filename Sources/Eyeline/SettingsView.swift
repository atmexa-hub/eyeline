import AppKit
import AVFoundation
import EyelineCore
import SwiftUI

enum SettingsPage: Int, CaseIterable, Identifiable {
    case general
    case prompter
    case voice
    case appearance
    case shortcuts
    case about

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .prompter: "Prompter"
        case .voice: "Voice"
        case .appearance: "Appearance"
        case .shortcuts: "Shortcuts"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .prompter: "text.aligncenter"
        case .voice: "waveform"
        case .appearance: "paintpalette"
        case .shortcuts: "keyboard"
        case .about: "info.circle"
        }
    }

    static func tourPage(_ tab: Int) -> SettingsPage {
        switch tab {
        case 0: .prompter
        case 1: .voice
        case 2: .shortcuts
        case 3: .general
        default: .prompter
        }
    }

    var previewsPanel: Bool {
        self == .prompter || self == .appearance
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var page: SettingsPage = .general
    @State private var devices: [MicDevice] = []
    @State private var previewing = false
    @State private var updateNote = ""
    @State private var presetName = ""
    @State private var recordingID: UInt32?
    @State private var catcher: ChordCatcher?

    var body: some View {
        HStack(spacing: 0) {
            List(selection: pageSelection) {
                ForEach(SettingsPage.allCases) { item in
                    Label(item.title, systemImage: item.symbol)
                        .tag(item)
                }
            }
            .listStyle(.sidebar)
            .frame(width: 196)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(resolvedPage.title)
                        .font(.system(size: 22, weight: .semibold))
                    pageBody
                }
                .frame(maxWidth: 540, alignment: .leading)
                .padding(22)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 780, height: 600)
        .background(settingsChrome)
        .preferredColorScheme(scheme)
        .background(CaptureShield(role: "settings"))
        .onAppear {
            refreshDevices()
            syncPreview(resolvedPage)
        }
        .onChange(of: resolvedPage) { _, newValue in
            syncPreview(newValue)
        }
        .onDisappear {
            catcher?.stop()
            model.session.endSettingsPreview()
            if previewing, !model.session.isPresenting {
                VoiceMonitor.shared.stop()
                previewing = false
            }
        }
    }

    private var scheme: ColorScheme? {
        switch model.settings.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    private var resolvedPage: SettingsPage {
        if TourDriver.shared.active || ProcessInfo.processInfo.arguments.contains("--tour") {
            return SettingsPage.tourPage(TourDriver.shared.settingsTab)
        }
        return page
    }

    private var pageSelection: Binding<SettingsPage> {
        Binding(
            get: { resolvedPage },
            set: { page = $0 }
        )
    }

    @ViewBuilder
    private var settingsChrome: some View {
        #if EYELINE_LIQUID_GLASS
        if #available(macOS 26, *) {
            Color.clear.glassEffect(.regular, in: Rectangle())
        } else {
            Rectangle().fill(.regularMaterial)
        }
        #else
        Rectangle().fill(.regularMaterial)
        #endif
    }

    @ViewBuilder
    private var pageBody: some View {
        switch resolvedPage {
        case .general: general
        case .prompter: prompter
        case .voice: voice
        case .appearance: appearance
        case .shortcuts: shortcuts
        case .about: about
        }
    }

    private var general: some View {
        settingsForm {
            Section("Startup") {
                Toggle("Launch at login", isOn: model.binding(\.launchAtLogin))
                Toggle("Countdown before start", isOn: model.binding(\.countdownEnabled))
                LabeledContent("Countdown") {
                    HStack {
                        Slider(value: countdownBinding, in: 0...10, step: 1)
                        Text("\(model.settings.countdownSeconds)s")
                            .monospacedDigit()
                            .frame(width: 32, alignment: .trailing)
                    }
                }
                Picker("Open in", selection: model.binding(\.floating)) {
                    Text("Notch").tag(false)
                    Text("Floating").tag(true)
                }
                .pickerStyle(.segmented)
            }
            Section("Privacy") {
                Toggle("Hide from screen sharing", isOn: model.binding(\.hideFromCapture))
                Text("When this is on, the prompter, the editor, and Settings stay out of screen shares, screenshots, and recordings. The speaking light is drawn inside the panel, in that same window.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Microphone Privacy Settings…") {
                    model.openMicrophonePrivacy()
                }
            }
            Section("Display") {
                Picker("Screen", selection: model.binding(\.displayID)) {
                    Text("Automatic").tag("")
                    ForEach(PrompterController.displayOptions(), id: \.id) { display in
                        Text(display.name).tag(display.id)
                    }
                }
                Text("The notch panel opens on this display. A floating window can still be dragged onto any screen, and it remembers where you left it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Accessibility") {
                Toggle("Larger text", isOn: model.binding(\.largerText))
                Toggle("Reduce motion", isOn: model.binding(\.reduceMotion))
                Picker("Appearance", selection: model.binding(\.appearance)) {
                    Text("System").tag(AppearanceMode.system)
                    Text("Light").tag(AppearanceMode.light)
                    Text("Dark").tag(AppearanceMode.dark)
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var prompter: some View {
        VStack(alignment: .leading, spacing: 16) {
            PromptLivePreview()
            settingsForm {
                Section("Placement") {
                    Picker("Mode", selection: model.binding(\.floating)) {
                        Text("Notch").tag(false)
                        Text("Floating").tag(true)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Size preset") {
                        HStack {
                            Slider(
                                value: Binding(
                                    get: { model.settings.sizeScale },
                                    set: { model.settings.applySizePreset($0) }
                                ),
                                in: 0.9...1.4
                            )
                            Text("\(Int((model.settings.sizeScale * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                    LabeledContent("Width") {
                        slider(model.binding(\.width), range: 320...1800, suffix: "pt")
                    }
                    LabeledContent("Height") {
                        slider(model.binding(\.height), range: 160...1400, suffix: "pt")
                    }
                    Text("Drag the side edges for width and the bottom edge for height. The preset jumps between 90% and 140% of the standard panel. Dragging is free beyond that, and the size is saved.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Section("Scroll") {
                    Picker("Mode", selection: scrollModeBinding) {
                        Text("Voice").tag(ScrollMode.voice)
                        Text("Continuous").tag(ScrollMode.continuous)
                        Text("Manual").tag(ScrollMode.manual)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Speed") {
                        slider(
                            Binding(
                                get: { model.settings.speed },
                                set: { model.settings.speed = SpeedSteps.nearest($0) }
                            ),
                            range: 8...128,
                            suffix: "pt/s"
                        )
                    }
                    Toggle("Adaptive tempo", isOn: model.binding(\.adaptiveTempo))
                    Toggle("Loop at the end", isOn: model.binding(\.loopScript))
                    Toggle("Invert trackpad", isOn: model.binding(\.invertTrackpad))
                }
            }
        }
    }

    private var voice: some View {
        settingsForm {
            Section("Microphone") {
                Picker("Input", selection: model.binding(\.microphoneID)) {
                    Text("System Default").tag("")
                    ForEach(devices) { device in
                        Text(device.name).tag(device.id)
                    }
                }
                LabeledContent("Sensitivity") {
                    Slider(value: model.binding(\.sensitivity), in: 0...1)
                }
                Toggle("Boost quiet microphones", isOn: model.binding(\.gainBoost))
                Toggle("Noise suppression", isOn: model.binding(\.noiseSuppression))
                HStack(spacing: 12) {
                    LevelMeter(active: previewing || model.session.isPresenting, color: model.settings.glowColor.color)
                        .frame(height: 18)
                    Button(previewing ? "Stop" : "Listen") {
                        togglePreview()
                    }
                }
                Text("Eyeline scrolls while you are speaking and waits when you stop. It uses loudness on this Mac. It does not transcribe, and it does not keep the audio.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)) { _ in
            refreshDevices()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification)) { _ in
            refreshDevices()
        }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 16) {
            PromptLivePreview()
            settingsForm {
                Section("Presets") {
                    HStack(spacing: 8) {
                        ForEach(EyelinePreset.allCases, id: \.rawValue) { preset in
                            Button(preset.title) {
                                model.settings.apply(preset)
                            }
                            .help(preset.detail)
                        }
                    }
                    HStack {
                        TextField("Preset name", text: $presetName)
                        Button("Save") { savePreset() }
                            .disabled(presetName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if !model.settings.customPresets.isEmpty {
                        ForEach(model.settings.customPresets) { preset in
                            HStack {
                                Button(preset.name) {
                                    model.settings.promptStyle = preset.style
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    model.settings.customPresets.removeAll { $0.id == preset.id }
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                Section("Type") {
                    Picker("Font", selection: model.binding(\.font)) {
                        Text("SF Pro").tag(PromptFont.system)
                        Text("Rounded").tag(PromptFont.rounded)
                        Text("Serif").tag(PromptFont.serif)
                        Text("Mono").tag(PromptFont.mono)
                    }
                    .pickerStyle(.segmented)
                    Picker("Weight", selection: model.binding(\.weight)) {
                        Text("Regular").tag(PromptWeight.regular)
                        Text("Medium").tag(PromptWeight.medium)
                        Text("Semibold").tag(PromptWeight.semibold)
                        Text("Bold").tag(PromptWeight.bold)
                    }
                    LabeledContent("Size") {
                        slider(model.binding(\.textSize), range: 16...96, suffix: "pt")
                    }
                    Toggle("Auto-fit text to window", isOn: model.binding(\.autoFitText))
                    LabeledContent("Line spacing") {
                        Slider(value: model.binding(\.lineSpacing), in: 0...0.8)
                    }
                    LabeledContent("Letter spacing") {
                        Slider(value: model.binding(\.letterSpacing), in: -0.5...4)
                    }
                    Picker("Alignment", selection: model.binding(\.alignment)) {
                        Text("Center").tag(ScriptAlignment.center)
                        Text("Left").tag(ScriptAlignment.leading)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Margins") {
                        slider(model.binding(\.margin), range: 16...80, suffix: "pt")
                    }
                    LabeledContent("Color") {
                        HStack(spacing: 8) {
                            SwatchRow(colors: PromptColor.textSwatches, selection: model.binding(\.textColor))
                            ColorPicker("", selection: textColorBinding, supportsOpacity: false)
                                .labelsHidden()
                        }
                    }
                }
                Section("Reading") {
                    Picker("Highlight", selection: model.binding(\.highlight)) {
                        Text("Off").tag(ReadHighlight.none)
                        Text("Line").tag(ReadHighlight.line)
                        Text("Word").tag(ReadHighlight.word)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent("Already read") {
                        Slider(value: model.binding(\.readDim), in: 0...1)
                    }
                    LabeledContent("Edge fade") {
                        Slider(value: model.binding(\.fade), in: 0...1)
                    }
                    Toggle("Eyeline guide", isOn: model.binding(\.showGuide))
                    LabeledContent("Visible lines") {
                        HStack {
                            Slider(value: visibleLinesBinding, in: 0...16, step: 1)
                            Text(model.settings.visibleLines == 0 ? "Auto" : "\(model.settings.visibleLines)")
                                .monospacedDigit()
                                .frame(width: 36, alignment: .trailing)
                        }
                    }
                    Toggle("Mirror horizontally", isOn: model.binding(\.mirrorText))
                    Toggle("Flip vertically", isOn: model.binding(\.flipText))
                }
                Section("Speaking light") {
                    LabeledContent("Color") {
                        HStack(spacing: 8) {
                            SwatchRow(colors: PromptColor.glowSwatches, selection: model.binding(\.glowColor))
                            ColorPicker("", selection: glowColorBinding, supportsOpacity: false)
                                .labelsHidden()
                        }
                    }
                    LabeledContent("Intensity") {
                        Slider(value: model.binding(\.glowIntensity), in: 0...1)
                    }
                    Text("The light rises from the bottom of the panel, behind the words, and is clipped to the panel. Nothing is drawn outside it.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var shortcuts: some View {
        settingsForm {
            Section {
                ForEach(GlobalShortcuts.shared.specs) { spec in
                    LabeledContent {
                        HStack(spacing: 6) {
                            ForEach(spec.keys, id: \.self) { key in
                                KeyCap(text: key)
                            }
                            Button(recordingID == spec.id ? "Press…" : "Change") {
                                beginRecording(spec.id)
                            }
                            .disabled(recordingID != nil && recordingID != spec.id)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(spec.name)
                            Text(spec.installed ? spec.detail : "This shortcut is already used by another app.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text("Global shortcuts work while other apps are in front. Use at least one modifier. Escape cancels recording. Arrow keys also scroll while the prompter is focused, and Option-arrow changes the pace.")
            }
            Section {
                Button("Restore Defaults") {
                    model.settings.shortcuts = .default
                }
            }
        }
    }

    private var about: some View {
        settingsForm {
            Section {
                LabeledContent("Version") {
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0")
                        .monospacedDigit()
                }
                LabeledContent("Scripts") {
                    Text("On this Mac")
                }
                Button("Check for Updates") {
                    Task { updateNote = await UpdateChecker.look() }
                }
                if !updateNote.isEmpty {
                    Text(updateNote)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Eyeline keeps scripts, settings, and microphone audio on this Mac. Checking for updates is the only network request, and it runs only when you ask.")
            }
        }
    }

    private func settingsForm<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Form {
            content()
        }
        .formStyle(.grouped)
    }

    private func slider(_ value: Binding<Double>, range: ClosedRange<Double>, suffix: String) -> some View {
        HStack {
            Slider(value: value, in: range)
            Text("\(Int(value.wrappedValue.rounded())) \(suffix)")
                .monospacedDigit()
                .frame(width: suffix == "pt/s" ? 64 : 52, alignment: .trailing)
        }
    }

    private var countdownBinding: Binding<Double> {
        Binding(
            get: { Double(model.settings.countdownSeconds) },
            set: { model.settings.countdownSeconds = Int($0.rounded()) }
        )
    }

    private var visibleLinesBinding: Binding<Double> {
        Binding(
            get: { Double(model.settings.visibleLines) },
            set: { model.settings.visibleLines = Int($0.rounded()) }
        )
    }

    private var scrollModeBinding: Binding<ScrollMode> {
        Binding(
            get: { model.settings.scrollMode },
            set: { mode in
                model.settings.scrollMode = mode
                model.settings.voiceEnabled = mode == .voice
            }
        )
    }

    private var textColorBinding: Binding<Color> {
        Binding(
            get: { model.settings.textColor.color },
            set: { model.settings.textColor = PromptColor($0) }
        )
    }

    private var glowColorBinding: Binding<Color> {
        Binding(
            get: { model.settings.glowColor.color },
            set: {
                model.settings.glowColor = PromptColor($0)
                model.settings.beamColor = PromptColor($0)
            }
        )
    }

    private func savePreset() {
        let name = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        model.settings.customPresets.append(
            NamedStyle(id: UUID(), name: name, style: model.settings.promptStyle)
        )
        presetName = ""
    }

    private func syncPreview(_ page: SettingsPage) {
        guard !TourDriver.shared.active, !ProcessInfo.processInfo.arguments.contains("--tour") else { return }
        if page.previewsPanel {
            model.session.beginSettingsPreview()
        } else {
            model.session.endSettingsPreview()
        }
    }

    private func beginRecording(_ id: UInt32) {
        catcher?.stop()
        recordingID = id
        let next = ChordCatcher(
            onChord: { chord in
                assign(chord, id: id)
            },
            onCancel: {
                recordingID = nil
                catcher?.stop()
            }
        )
        catcher = next
        next.start()
    }

    private func assign(_ chord: KeyChord, id: UInt32) {
        switch id {
        case 1: model.settings.shortcuts.startPause = chord
        case 2: model.settings.shortcuts.faster = chord
        case 3: model.settings.shortcuts.slower = chord
        case 4: model.settings.shortcuts.nextCue = chord
        case 5: model.settings.shortcuts.previousCue = chord
        case 6: model.settings.shortcuts.showHide = chord
        default: break
        }
        recordingID = nil
        catcher?.stop()
    }

    private func refreshDevices() {
        devices = VoiceMonitor.shared.microphones()
        if !model.settings.microphoneID.isEmpty,
           !devices.contains(where: { $0.id == model.settings.microphoneID }) {
            model.settings.microphoneID = ""
        }
    }

    private func togglePreview() {
        if previewing {
            if !model.session.isPresenting {
                VoiceMonitor.shared.stop()
            }
            previewing = false
            return
        }
        Task {
            let allowed = await VoiceMonitor.shared.prepare()
            guard allowed else {
                model.openMicrophonePrivacy()
                return
            }
            if !VoiceMonitor.shared.running {
                try? VoiceMonitor.shared.start()
            }
            previewing = true
        }
    }
}

struct SwatchRow: View {
    var colors: [PromptColor]
    @Binding var selection: PromptColor

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, swatch in
                Button {
                    selection = swatch
                } label: {
                    Circle()
                        .fill(swatch.color)
                        .frame(width: 18, height: 18)
                        .overlay {
                            Circle().strokeBorder(
                                selection == swatch ? Color.primary : Color.primary.opacity(0.18),
                                lineWidth: selection == swatch ? 2 : 1
                            )
                        }
                        .padding(3)
                        .background {
                            if selection == swatch {
                                Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("Choose this color")
            }
        }
    }
}

struct LevelMeter: View {
    var active: Bool
    var color: Color
    @State private var level = 0.0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(color)
                    .frame(width: max(8, geo.size.width * level))
            }
        }
        .frame(height: 8)
        .onReceive(Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()) { _ in
            guard active else {
                level = 0
                return
            }
            let raw = normalizedVoiceLevel(
                rms: VoiceMonitor.shared.currentRMS(),
                gainBoost: AppModel.shared.settings.gainBoost
            )
            level += (raw - level) * 0.45
        }
        .accessibilityLabel("Microphone level")
    }
}

struct PromptLivePreview: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let settings = model.settings
        let parsed = ScriptMarkup.parse(model.scripts.selected?.body ?? SampleScript.body)
        let layout = TextLayout.layout(
            lines: parsed.lines,
            settings: settings,
            panelWidth: 520,
            panelHeight: 168,
            preferredInset: 28
        )
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.black)
            InteriorGlow(level: 0.62, color: settings.glowColor.color, intensity: settings.glowIntensity)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            ScriptCanvas(token: previewToken(layout), layout: layout, settings: settings)
                .frame(width: 520, height: layout.lineHeight * 4, alignment: .top)
                .offset(y: 8)
                .mask(
                    LinearGradient(
                        colors: [.clear, .black, .black, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            if settings.showGuide {
                Capsule()
                    .fill(.white.opacity(0.35))
                    .frame(width: 180, height: 1.5)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 36)
            }
        }
        .frame(height: 168)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
        .accessibilityLabel("Prompter preview")
    }

    private func previewToken(_ layout: PromptLayout) -> Int {
        var hasher = Hasher()
        hasher.combine(layout.fontSize)
        hasher.combine(layout.blocks.map(\.text).joined(separator: "\n"))
        hasher.combine(model.settings.mirrorText)
        hasher.combine(model.settings.textColor.red)
        return hasher.finalize()
    }
}

private struct KeyCap: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(.separator, lineWidth: 0.5)
            }
    }
}

final class ChordCatcher: @unchecked Sendable {
    var onChord: (KeyChord) -> Void
    var onCancel: () -> Void
    private var monitor: Any?

    init(onChord: @escaping (KeyChord) -> Void, onCancel: @escaping () -> Void) {
        self.onChord = onChord
        self.onCancel = onCancel
    }

    func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.onCancel() }
                }
                return nil
            }
            if let chord = KeyLabels.chord(from: event) {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.onChord(chord) }
                }
                return nil
            }
            return nil
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }
}
