import EyelineCore
import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var listening = false
    @State private var micAllowed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "eye")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(red: 0.18, green: 0.62, blue: 0.58))
                Text("Eyeline")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("\(step + 1) of 4")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 18)
            Group {
                switch step {
                case 0: welcome
                case 1: microphone
                case 2: calibrate
                default: tour
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                Button("Skip") { finish() }
                    .buttonStyle(.borderless)
                Spacer()
                if step > 0 {
                    Button("Back") { step -= 1 }
                }
                Button(step == 3 ? "Start writing" : "Continue") {
                    if step == 3 {
                        finish()
                    } else {
                        step += 1
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: [])
            }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 460, height: 420)
        .onDisappear {
            if listening, !model.session.isPresenting {
                VoiceMonitor.shared.stop()
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Read while you look into the lens.")
                .font(.system(size: 26, weight: .semibold))
            Text("Eyeline keeps the script in a black panel under the camera. It moves when you speak, waits when you stop, and stays off screen recordings.")
                .font(.body)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                label("text.aligncenter", "Your scripts stay on this Mac.")
                label("waveform", "Voice scrolling uses the microphone. Nothing is recorded.")
                label("rectangle.topthird.inset.filled", "Dock it under the notch, or float it on any display.")
            }
            .padding(.top, 8)
        }
    }

    private var microphone: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Allow the microphone")
                .font(.system(size: 26, weight: .semibold))
            Text("Eyeline listens only while you are prompting or checking the meter. Audio never leaves this Mac.")
                .foregroundStyle(.secondary)
            Button(micAllowed ? "Microphone ready" : "Allow Microphone") {
                Task {
                    micAllowed = await VoiceMonitor.shared.prepare()
                    if !micAllowed {
                        model.openMicrophonePrivacy()
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            if !micAllowed {
                Text("If you skip this, the script can still scroll on a timer.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var calibrate: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Check your level")
                .font(.system(size: 26, weight: .semibold))
            Text("Speak a sentence. The bar should move when you talk and settle when you stop.")
                .foregroundStyle(.secondary)
            LevelMeter(active: listening, color: model.settings.glowColor.color)
                .frame(height: 18)
            LabeledContent("Sensitivity") {
                Slider(value: model.binding(\.sensitivity), in: 0...1)
            }
            Button(listening ? "Stop" : "Listen") {
                toggle()
            }
        }
    }

    private var tour: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Three things to remember")
                .font(.system(size: 26, weight: .semibold))
            label("play.fill", "Start with the button or ⌘↩. A short countdown gives you a breath.")
            label("pause.fill", "Hover the panel to pause. Click it to hold. Move away and it continues.")
            label("arrow.up.and.down", "Drag the edges to resize. Drag a floating window from anywhere on its background.")
            Text("Lines that start with # are sections. You can jump to them from the list on the right.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    private func label(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
                .font(.body)
                .foregroundStyle(.primary)
        } icon: {
            Image(systemName: symbol)
                .frame(width: 22)
                .foregroundStyle(Color(red: 0.18, green: 0.62, blue: 0.58))
        }
    }

    private func toggle() {
        if listening {
            if !model.session.isPresenting {
                VoiceMonitor.shared.stop()
            }
            listening = false
            return
        }
        Task {
            let allowed = await VoiceMonitor.shared.prepare()
            micAllowed = allowed
            guard allowed else {
                model.openMicrophonePrivacy()
                return
            }
            if !VoiceMonitor.shared.running {
                try? VoiceMonitor.shared.start()
            }
            listening = true
        }
    }

    private func finish() {
        if listening, !model.session.isPresenting {
            VoiceMonitor.shared.stop()
        }
        model.settings.finishedOnboarding = true
        dismiss()
    }
}

struct WindowRestorer: NSViewRepresentable {
    func makeNSView(context: Context) -> RestorerView {
        RestorerView()
    }

    func updateNSView(_ nsView: RestorerView, context: Context) {}
}

final class RestorerView: NSView {
    private var observing = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, !observing else { return }
        observing = true
        if ProcessInfo.processInfo.arguments.contains("--tour") { return }
        if let saved = UserDefaults.standard.string(forKey: "eyeline.editor.frame") {
            let rect = NSRectFromString(saved)
            let usable = rect.width > 400 && rect.height > 300
            let onScreen = NSScreen.screens.contains { $0.frame.intersects(rect) }
            if usable, onScreen {
                window.setFrame(rect, display: false)
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(save), name: NSWindow.didMoveNotification, object: window)
        NotificationCenter.default.addObserver(self, selector: #selector(save), name: NSWindow.didResizeNotification, object: window)
    }

    @objc private func save() {
        guard let window else { return }
        UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: "eyeline.editor.frame")
    }
}
