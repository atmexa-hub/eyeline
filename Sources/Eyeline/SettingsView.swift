import AppKit
import AVFoundation
import EyelineCore
import ServiceManagement
import SwiftUI

enum SettingsSection: Int, CaseIterable, Identifiable, Hashable {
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
        case .prompter: "text.viewfinder"
        case .voice: "waveform"
        case .appearance: "paintpalette"
        case .shortcuts: "keyboard"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var section: SettingsSection = .general
    @State private var devices: [MicDevice] = []
    @State private var previewing = false
    @State private var loginNote = ""
    @State private var presetName = ""
    @State private var namingPreset = false
    @State private var updateNote = "Check GitHub when you want to know if a newer Eyeline is out."
    @State private var checkingUpdate = false
    private var recorder: ShortcutRecorder { ShortcutRecorder.shared }

    var body: some View {
        HStack(spacing: 0) {
            List(SettingsSection.allCases, selection: sectionBinding) { item in
                Label(item.title, systemImage: item.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .tag(item)
            }
            .listStyle(.sidebar)
            .frame(width: 188)
            Divider()
            ScrollView {
                detail
                    .frame(maxWidth: 560, alignment: .leading)
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(minWidth: 760, minHeight: 560)
        .tint(EyelineTint.copper)
        .preferredColorScheme(colorScheme)
        .background(CaptureShield(role: "settings"))
        .alert("Save Preset", isPresented: $namingPreset) {
            TextField("Name", text: $presetName)
            Button("Save") { savePreset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current text, glow, and layout are stored on this Mac.")
        }
    }

    private var sectionBinding: Binding<SettingsSection?> {
        Binding(
            get: { TourDriver.shared.active ? TourDriver.shared.settingsSection : section },
            set: { if let newValue = $0 { section = newValue } }
        )
    }

    private var currentSection: SettingsSection {
        sectionBinding.wrappedValue ?? .general
    }

    private var colorScheme: ColorScheme? {
        switch model.settings.interfaceStyle {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch currentSection {
        case .general: general
        case .prompter: prompter
        case .voice: voice
        case .appearance: appearance
        case .shortcuts: shortcuts
        case .about: about
        }
    }

    private var general: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: launchBinding)
                if !loginNote.isEmpty {
                    Text(loginNote)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Picker("Open the prompter", selection: model.binding(\.floating)) {
                    Text("Under the camera").tag(false)
                    Text("Floating window").tag(true)
                }
                Picker("Display", selection: model.binding(\.displayID)) {
                    Text("Automatic").tag(0)
                    ForEach(displayRows) { row in
                        Text(row.name).tag(row.id)
                    }
                }
            }
            Section("Before you speak") {
                Stepper(value: model.binding(\.countdownSeconds), in: 0...10) {
                    Text(model.settings.countdownSeconds == 0 ? "No countdown" : "\(model.settings.countdownSeconds) second countdown")
                }
                Text("Start still uses ⌘↩. Zero skips the count.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Privacy") {
                Toggle("Hide from screen sharing", isOn: captureBinding)
                Label("Scripts stay in Application Support on this Mac", systemImage: "internaldrive")
                Label("The microphone is only listened to while prompting or previewing", systemImage: "mic")
                Label("Update check is the only network call, and only when you press it", systemImage: "network")
                Button("Microphone Privacy Settings…") {
                    model.openMicrophonePrivacy()
                }
            }
        }
        .formStyle(.grouped)
    }

    private var prompter: some View {
        Form {
            Section("Scroll") {
                Picker("Mode", selection: modeBinding) {
                    ForEach(ScrollMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                LabeledContent("Speed") {
                    HStack {
                        Slider(value: speedBinding, in: 8...128)
                        Text("\(Int(model.settings.speed.rounded()))")
                            .monospacedDigit()
                            .frame(width: 36, alignment: .trailing)
                    }
                }
                Toggle("Adaptive tempo", isOn: model.binding(\.adaptiveTempo))
                Toggle("Loop at the end", isOn: model.binding(\.loopScript))
                Toggle("Invert trackpad", isOn: model.binding(\.invertTrackpad))
            }
            Section("Size") {
                LabeledContent("Preset") {
                    HStack {
                        Slider(value: percentBinding, in: 90...140, step: 1)
                        Text("\(Int(percentBinding.wrappedValue.rounded()))%")
                            .monospacedDigit()
                            .frame(width: 48, alignment: .trailing)
                    }
                }
                LabeledContent("Width") {
                    HStack {
                        Slider(value: preview(\.width), in: 180...1400)
                        Text("\(Int(model.settings.width.rounded()))")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                LabeledContent("Height") {
                    HStack {
                        Slider(value: preview(\.height), in: 120...1000)
                        Text("\(Int(model.settings.height.rounded()))")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                Text("Drag any edge of the panel for a size outside this preset. The panel remembers it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var voice: some View {
        Form {
            Section("Microphone") {
                Picker("Input", selection: model.binding(\.microphoneID)) {
                    Text("System Default").tag("")
                    ForEach(devices) { device in
                        Text(device.name).tag(device.id)
                    }
                }
                .onAppear(perform: refreshDevices)
                LabeledContent("Sensitivity") {
                    Slider(value: model.binding(\.sensitivity), in: 0...1)
                }
                Toggle("Noise suppression", isOn: model.binding(\.noiseSuppression))
                Toggle("Boost quiet microphones", isOn: model.binding(\.gainBoost))
                VStack(alignment: .leading, spacing: 8) {
                    VoiceMeter(active: previewing || model.session.isPresenting, color: model.settings.glow.color.color)
                        .frame(height: 22)
                    Button(previewing ? "Stop Preview" : "Preview Level") {
                        togglePreview()
                    }
                }
                Text("Eyeline listens to loudness, not words. It advances while you speak and waits when you stop.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onDisappear {
            if previewing, !model.session.isPresenting {
                VoiceMonitor.shared.stop()
                previewing = false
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
        Form {
            Section("Text") {
                Picker("Font", selection: preview(\.font)) {
                    ForEach(PromptFont.allCases, id: \.self) { font in
                        Text(font.title).tag(font)
                    }
                }
                Picker("Weight", selection: preview(\.weight)) {
                    ForEach(PromptWeight.allCases, id: \.self) { weight in
                        Text(weight.title).tag(weight)
                    }
                }
                slider("Size", value: preview(\.textSize), range: 16...80, suffix: "\(Int(model.settings.textSize.rounded()))")
                HStack(spacing: 8) {
                    ForEach([24.0, 32, 40, 56, 72], id: \.self) { size in
                        Button("\(Int(size))") {
                            model.settings.textSize = size
                            model.session.previewAppearance()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                slider("Line spacing", value: preview(\.lineSpacing), range: 0.9...2.0, suffix: String(format: "%.2f", model.settings.lineSpacing))
                slider("Letter spacing", value: preview(\.letterSpacing), range: -0.5...4, suffix: String(format: "%.1f", model.settings.letterSpacing))
                Picker("Alignment", selection: preview(\.alignment)) {
                    ForEach(ScriptAlignment.allCases, id: \.self) { alignment in
                        Text(alignment.title).tag(alignment)
                    }
                }
                slider("Margins", value: preview(\.margin), range: 12...72, suffix: "\(Int(model.settings.margin.rounded()))")
                LabeledContent("Color") {
                    swatches(PromptColor.textSwatches, selection: preview(\.textColor))
                }
                Toggle("Mirror horizontally", isOn: preview(\.mirrorText))
                Toggle("Flip vertically", isOn: preview(\.flipVertical))
                Toggle("Auto-fit text to window", isOn: preview(\.autoFit))
            }
            Section("Reading") {
                Picker("Highlight", selection: preview(\.highlight)) {
                    ForEach(LineHighlight.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                slider("Dim read lines", value: preview(\.readDim), range: 0...0.85, suffix: "\(Int(model.settings.readDim * 100))%")
                slider("Edge fade", value: preview(\.fadeAmount), range: 0...1, suffix: "\(Int(model.settings.fadeAmount * 100))%")
                Toggle("Eyeline guide", isOn: preview(\.showGuide))
                Stepper(value: preview(\.visibleLines), in: 0...12) {
                    Text(model.settings.visibleLines == 0 ? "Visible lines follow the window" : "\(model.settings.visibleLines) visible lines")
                }
            }
            Section("Glow") {
                LabeledContent("Color") {
                    HStack(spacing: 8) {
                        ForEach(GlowPalette.allCases, id: \.self) { glow in
                            Button {
                                model.settings.glow = glow
                                model.settings.beamColor = glow.color
                                model.session.previewAppearance()
                            } label: {
                                Circle()
                                    .fill(glow.color.color)
                                    .frame(width: 18, height: 18)
                                    .overlay {
                                        Circle().strokeBorder(.primary.opacity(model.settings.glow == glow ? 0.9 : 0), lineWidth: 1.5)
                                    }
                            }
                            .buttonStyle(.plain)
                            .help(glow.title)
                        }
                    }
                }
                slider("Intensity", value: preview(\.glowIntensity), range: 0...1, suffix: "\(Int(model.settings.glowIntensity * 100))%")
            }
            Section("Presets") {
                ForEach(LookPreset.builtins) { preset in
                    Button(preset.name) {
                        model.settings.apply(preset)
                        model.session.previewAppearance()
                    }
                }
                ForEach(model.settings.presets) { preset in
                    HStack {
                        Button(preset.name) {
                            model.settings.apply(preset)
                            model.session.previewAppearance()
                        }
                        Spacer()
                        Button(role: .destructive) {
                            model.settings.presets.removeAll { $0.id == preset.id }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Button("Save Current as Preset…") {
                    presetName = ""
                    namingPreset = true
                }
            }
            Section("App") {
                Picker("Appearance", selection: model.binding(\.interfaceStyle)) {
                    ForEach(InterfaceStyle.allCases, id: \.self) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Motion", selection: model.binding(\.motion)) {
                    ForEach(MotionPreference.allCases, id: \.self) { motion in
                        Text(motion.title).tag(motion)
                    }
                }
                Toggle("Larger text", isOn: preview(\.largerText))
            }
        }
        .formStyle(.grouped)
    }

    private var shortcuts: some View {
        Form {
            Section {
                ForEach(GlobalShortcuts.shared.specs) { spec in
                    LabeledContent {
                        HStack(spacing: 8) {
                            HStack(spacing: 4) {
                                ForEach(spec.keys, id: \.self) { key in
                                    KeyCap(text: key)
                                }
                            }
                            Button(recorder.action == spec.action ? "Listening…" : "Change") {
                                recorder.begin(spec.action)
                            }
                            .disabled(recorder.action != nil && recorder.action != spec.action)
                            Button("Reset") {
                                GlobalShortcuts.shared.reset(spec.action)
                            }
                            .disabled(!model.settings.customShortcuts.contains { $0.action == spec.action })
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(spec.name)
                            Text(spec.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text(recorder.message.isEmpty ? "These work while other apps are in front. Arrow keys also change pace when the prompter is focused." : recorder.message)
                if GlobalShortcuts.shared.specs.contains(where: { $0.installed == false }) {
                    Text("One of these is already taken by another app, so it was not registered.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var about: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Eyeline")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Version \(version) (\(build))")
                        .foregroundStyle(.secondary)
                    Text("A teleprompter that sits under the camera.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                Button(checkingUpdate ? "Checking…" : "Check for Updates") {
                    checkForUpdates()
                }
                .disabled(checkingUpdate)
                Text(updateNote)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("On this Mac") {
                Text("Scripts, versions, and session history are stored in ~/Library/Application Support/Eyeline. Nothing is uploaded. This copy is ad-hoc signed until you notarize it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private struct DisplayRow: Identifiable {
        var id: Int
        var name: String
    }

    private var displayRows: [DisplayRow] {
        NSScreen.screens.map { screen in
            DisplayRow(id: PrompterController.displayID(of: screen), name: screen.localizedName)
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, suffix: String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range)
                Text(suffix)
                    .monospacedDigit()
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }

    private func swatches(_ colors: [PromptColor], selection: Binding<PromptColor>) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, swatch in
                Button {
                    selection.wrappedValue = swatch
                } label: {
                    Circle()
                        .fill(swatch.color)
                        .frame(width: 18, height: 18)
                        .overlay {
                            Circle().strokeBorder(.primary.opacity(selection.wrappedValue == swatch ? 0.9 : 0.15), lineWidth: selection.wrappedValue == swatch ? 1.6 : 0.5)
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { model.settings.launchAtLogin },
            set: { enabled in
                model.settings.launchAtLogin = enabled
                loginNote = LoginItem.setEnabled(enabled) ?? ""
                if !loginNote.isEmpty {
                    model.settings.launchAtLogin = false
                }
            }
        )
    }

    private var captureBinding: Binding<Bool> {
        Binding(
            get: { model.settings.hideFromCapture },
            set: { hidden in
                model.settings.hideFromCapture = hidden
                CaptureVisibility.applyToAllWindows()
            }
        )
    }

    private var modeBinding: Binding<ScrollMode> {
        Binding(
            get: { model.settings.scrollMode },
            set: { mode in
                model.settings.scrollMode = mode
                if mode == .voice { model.settings.voiceEnabled = true }
                model.session.previewAppearance()
            }
        )
    }

    private var speedBinding: Binding<Double> {
        Binding(
            get: { model.settings.speed },
            set: {
                model.settings.speed = SpeedSteps.nearest($0)
                model.session.previewAppearance()
            }
        )
    }

    private var percentBinding: Binding<Double> {
        Binding(
            get: { min(max(model.settings.sizePercent, 90), 140) },
            set: { percent in
                model.settings.apply(percent: percent)
                model.session.previewAppearance()
            }
        )
    }

    private func preview<Value>(_ keyPath: WritableKeyPath<PrompterSettings, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { newValue in
                model.settings[keyPath: keyPath] = newValue
                model.session.previewAppearance()
            }
        )
    }

    private func savePreset() {
        let name = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        model.settings.presets.append(model.settings.capturingLook(named: name))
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

    private func checkForUpdates() {
        checkingUpdate = true
        updateNote = "Checking…"
        Task {
            defer { checkingUpdate = false }
            do {
                guard let url = URL(string: "https://api.github.com/repos/atmexa-hub/eyeline/releases/latest") else { return }
                var request = URLRequest(url: url)
                request.setValue("Eyeline", forHTTPHeaderField: "User-Agent")
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.timeoutInterval = 15
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    updateNote = "The update server didn’t answer."
                    return
                }
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                let tag = json?["tag_name"] as? String ?? ""
                let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
                if VersionCompare.isNewer(tag, than: current) {
                    updateNote = "\(tag) is available on the Eyeline releases page."
                } else {
                    updateNote = "You’re on the latest release (\(current))."
                }
            } catch {
                updateNote = "Couldn’t check for updates."
            }
        }
    }
}

enum LoginItem {
    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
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

struct VoiceMeter: View {
    var active: Bool
    var color: Color
    @State private var level = 0.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(color)
                        .frame(width: max(8, geo.size.width * level))
                }
            }
            .onChange(of: timeline.date) { _, _ in
                guard active else { return }
                let raw = normalizedVoiceLevel(
                    rms: VoiceMonitor.shared.currentRMS(),
                    gainBoost: AppModel.shared.settings.gainBoost
                )
                level += (raw - level) * 0.45
            }
        }
    }
}
