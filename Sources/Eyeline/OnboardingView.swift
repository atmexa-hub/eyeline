import EyelineCore
import SwiftUI

struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @State private var listening = false
    @State private var level = 0.0
    @State private var denied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(index <= page ? EyelineTint.copper : Color.secondary.opacity(0.25))
                        .frame(width: index == page ? 22 : 8, height: 6)
                }
                Spacer()
                Button("Skip") { finish() }
                    .buttonStyle(.borderless)
            }
            .padding(.bottom, 22)
            Group {
                switch page {
                case 0: welcome
                case 1: microphone
                case 2: guide
                default: ready
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                if page > 0 {
                    Button("Back") { page -= 1 }
                        .buttonStyle(.borderless)
                }
                Spacer()
                Button(page == 3 ? "Start Writing" : "Continue") {
                    if page == 3 { finish() } else { page += 1 }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 520, height: 420)
        .tint(EyelineTint.copper)
        .onDisappear {
            if listening, !AppModel.shared.session.isPresenting {
                VoiceMonitor.shared.stop()
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Read into the lens")
                .font(.system(size: 28, weight: .semibold))
            Text("Eyeline keeps your script in a black panel under the camera, so you can talk to a person instead of to a page. It also detaches into a window you can park on a second display or a glass rig.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Label("Everything stays on this Mac.", systemImage: "lock")
                .font(.system(size: 13, weight: .medium))
                .padding(.top, 8)
        }
    }

    private var microphone: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Let the script follow your voice")
                .font(.system(size: 28, weight: .semibold))
            Text("While you speak, the words move. When you stop, they wait. Eyeline uses loudness only. It does not transcribe you, and it does not keep the audio.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VoiceMeter(active: listening, color: EyelineTint.copper)
                .frame(height: 18)
                .padding(.top, 8)
            if denied {
                Text("Microphone access is off. You can still scroll on a timer, or turn it on in Privacy Settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Open Privacy Settings") { AppModel.shared.openMicrophonePrivacy() }
            } else {
                Button(listening ? "Listening…" : "Allow Microphone") { arm() }
                    .disabled(listening)
            }
        }
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Three things to remember")
                .font(.system(size: 28, weight: .semibold))
            cue("⌘↩", "Start. A short countdown, then the panel opens under the camera.")
            cue("Hover", "The panel pauses. Click pause to hold it, or collapse it to a tab.")
            cue("Edges", "Drag an edge to resize. In the floating window, drag the background to move it.")
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You’re set")
                .font(.system(size: 28, weight: .semibold))
            Text("The Welcome script is already open. Lines that start with # are sections. Drop in a text, Markdown, RTF, Word, or PDF file whenever you want another one.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func cue(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .frame(width: 64, alignment: .leading)
                .foregroundStyle(EyelineTint.copper)
            Text(detail)
                .font(.system(size: 14))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func arm() {
        Task {
            let allowed = await VoiceMonitor.shared.prepare()
            if !allowed {
                denied = true
                return
            }
            if !VoiceMonitor.shared.running {
                try? VoiceMonitor.shared.start()
            }
            listening = true
        }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "eyeline.onboarding.done")
        if listening, !AppModel.shared.session.isPresenting {
            VoiceMonitor.shared.stop()
        }
        dismiss()
    }
}
