import AppKit
import AVFoundation
import EyelineCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var devices: [MicDevice] = []
    @State private var previewing = false

    @State private var tab = 0

    var body: some View {
        TabView(selection: tabSelection) {
            ScrollView(.vertical) {
                prompter
                    .frame(maxWidth: .infinity, minHeight: 720, alignment: .top)
            }
            .tabItem { Label("Prompter", systemImage: "rectangle.topthird.inset.filled") }
            .tag(0)
            ScrollView(.vertical) {
                voice
            }
            .tabItem { Label("Voice", systemImage: "waveform") }
            .tag(1)
            ScrollView(.vertical) {
                shortcuts
            }
            .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            .tag(2)
            ScrollView(.vertical) {
                privacy
            }
            .tabItem { Label("Privacy", systemImage: "lock") }
            .tag(3)
        }
        .frame(width: 560, height: 560)
        .background(CaptureShield(role: "settings"))
    }

    /// Normal use keeps the first tab selected. `--tour` can point this at each tab.
    private var tabSelection: Binding<Int> {
        Binding(
            get: {
                if TourDriver.shared.active {
                    return TourDriver.shared.settingsTab
                }
                return tab
            },
            set: { tab = $0 }
        )
    }

    private var prompter: some View {
        Form {
            Section("Window") {
                LabeledContent("Width") {
                    HStack {
                        Slider(value: model.binding(\.width), in: 320...1400)
                        Text("\(Int(model.settings.width.rounded()))")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                LabeledContent("Height") {
                    HStack {
                        Slider(value: model.binding(\.height), in: 160...900)
                        Text("\(Int(model.settings.height.rounded()))")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                Toggle("Floating window", isOn: model.binding(\.floating))
                Text("The notch panel stays black so it disappears into the camera housing. Floating mode is a glass window you can park anywhere, including on a classic teleprompter rig.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Text") {
                LabeledContent("Size") {
                    HStack {
                        Slider(value: model.binding(\.textSize), in: 16...80)
                        Text("\(Int(model.settings.textSize.rounded()))")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                Picker("Alignment", selection: model.binding(\.alignment)) {
                    Text("Center").tag(ScriptAlignment.center)
                    Text("Leading").tag(ScriptAlignment.leading)
                }
                LabeledContent("Color") {
                    HStack(spacing: 8) {
                        colorSwatches(selection: model.binding(\.textColor))
                        ColorPicker("", selection: textColorBinding, supportsOpacity: false)
                            .labelsHidden()
                    }
                }
                Toggle("Mirror horizontally", isOn: model.binding(\.mirrorText))
                Toggle("Loop at the end", isOn: model.binding(\.loopScript))
            }
            Section("Scroll") {
                LabeledContent("Speed") {
                    HStack {
                        Slider(
                            value: Binding(
                                get: { model.settings.speed },
                                set: { model.settings.speed = SpeedSteps.nearest($0) }
                            ),
                            in: 8...128
                        )
                        Text("\(Int(model.settings.speed.rounded())) pt/s")
                            .monospacedDigit()
                            .frame(width: 72, alignment: .trailing)
                    }
                }
                Toggle("Countdown", isOn: model.binding(\.countdownEnabled))
                Toggle("Invert trackpad", isOn: model.binding(\.invertTrackpad))
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private var voice: some View {
        Form {
            Section("Microphone") {
                Toggle("Scroll while you speak", isOn: model.binding(\.voiceEnabled))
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
                Toggle("Boost quiet microphones", isOn: model.binding(\.gainBoost))
                HStack(spacing: 12) {
                    VoiceMeter(active: previewing, color: model.settings.beamColor.color)
                        .frame(height: 18)
                    Button(previewing ? "Stop Preview" : "Preview") {
                        togglePreview()
                    }
                }
                Text("Eyeline uses the loudness of your voice, not a transcript. It scrolls while you are speaking and pauses when you go quiet. Headphones help in a noisy room.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Beam") {
                LabeledContent("Color") {
                    HStack(spacing: 8) {
                        colorSwatches(selection: model.binding(\.beamColor))
                        ColorPicker("", selection: beamColorBinding, supportsOpacity: false)
                            .labelsHidden()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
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

    private var shortcuts: some View {
        Form {
            Section {
                ForEach(GlobalShortcuts.shared.specs) { spec in
                    LabeledContent {
                        HStack(spacing: 4) {
                            ForEach(spec.keys, id: \.self) { key in
                                KeyCap(text: key)
                            }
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
                Text("These shortcuts work while other apps are in front. They use Control and Option so they stay out of the way of typing.")
                if GlobalShortcuts.shared.specs.contains(where: { $0.installed == false }) {
                    Text("One of these is already taken by another app, so it was not registered.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private var privacy: some View {
        Form {
            Section {
                Label("Scripts stay on this Mac", systemImage: "internaldrive")
                Label("The microphone is only listened to while prompting or previewing", systemImage: "mic")
                Label("No account, no network, no analytics", systemImage: "network.slash")
            }
            Section("Screen sharing") {
                Text("The prompter and the editor are marked invisible to screen capture. A shared screen, a screenshot, or a screen recording should not include them.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Button("Microphone Privacy Settings…") {
                    model.openMicrophonePrivacy()
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
    }

    private var textColorBinding: Binding<Color> {
        Binding(
            get: { model.settings.textColor.color },
            set: { model.settings.textColor = PromptColor($0) }
        )
    }

    private var beamColorBinding: Binding<Color> {
        Binding(
            get: { model.settings.beamColor.color },
            set: { model.settings.beamColor = PromptColor($0) }
        )
    }

    private func colorSwatches(selection: Binding<PromptColor>) -> some View {
        let swatches: [PromptColor] = [.paper, .mist, .amber, .lens]
        return HStack(spacing: 6) {
            ForEach(Array(swatches.enumerated()), id: \.offset) { _, swatch in
                Button {
                    selection.wrappedValue = swatch
                } label: {
                    Circle()
                        .fill(swatch.color)
                        .frame(width: 16, height: 16)
                        .overlay {
                            Circle().strokeBorder(.white.opacity(0.7), lineWidth: selection.wrappedValue == swatch ? 1.5 : 0)
                        }
                }
                .buttonStyle(.plain)
            }
        }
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

private struct VoiceMeter: View {
    var active: Bool
    var color: Color
    @State private var level = 0.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { timeline in
            Capsule()
                .fill(color.opacity(0.85))
                .frame(width: 10 + level * 180, height: 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onChange(of: timeline.date) { _, _ in
                    guard active else { return }
                    let raw = normalizedVoiceLevel(
                        rms: VoiceMonitor.shared.currentRMS(),
                        gainBoost: AppModel.shared.settings.gainBoost
                    )
                    level += (raw - level) * 0.4
                }
        }
    }
}
