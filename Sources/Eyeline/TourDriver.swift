import AppKit
import Foundation
import SwiftUI

/// Drives the existing screens for the screenshot workflow. It runs only when the
/// process was launched with `--tour`, and it does not add any product UI.
@MainActor
@Observable
final class TourDriver {
    static let shared = TourDriver()

    private(set) var active = false
    var settingsTab = 0
    var settingsSection: SettingsSection = .prompter
    /// When set during a tour, the voice beam follows this level instead of the microphone.
    var previewLevel: Double?
    /// Keeps a scripted hover from being cleared by a mouse-exit on the CI desktop.
    var lockHover = false

    private let directory = URL(fileURLWithPath: "/tmp/eyeline-tour", isDirectory: true)
    private var settingsWindow: NSWindow?

    private init() {}

    func run() {
        guard !active else { return }
        active = true
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        Task { await self.sequence() }
    }

    private func sequence() async {
        await pause(1.2)
        NSApp.activate()
        AppModel.shared.showEditor()
        await mark("editor-first-launch", settle: 0.7, dwell: 2.4)

        // Keep the microphone off for the whole tour so CI never waits on a permission dialog.
        AppModel.shared.settings.voiceEnabled = false
        AppModel.shared.session.beginTourCountdown()
        AppModel.shared.session.layoutGeneration &+= 1
        await mark("countdown", settle: 1.15, dwell: 2.4)

        AppModel.shared.session.beginTourLive(paused: true)
        await mark("notch-idle", settle: 1.15, dwell: 2.4)

        AppModel.shared.session.setTourPaused(false)
        await mark("notch-scrolling", settle: 0.35, dwell: 3.6)

        AppModel.shared.session.setTourPaused(true)
        AppModel.shared.session.scroll.reset()
        AppModel.shared.settings.voiceEnabled = true
        previewLevel = 0.82
        AppModel.shared.session.voiceLevel = 0.82
        AppModel.shared.session.glowLevel = 0.82
        AppModel.shared.session.setHovering(false)
        AppModel.shared.session.layoutGeneration &+= 1
        await mark("voice-beam", settle: 0.9, dwell: 2.4)

        lockHover = true
        AppModel.shared.session.setHovering(true)
        AppModel.shared.session.layoutGeneration &+= 1
        await mark("hover-controls", settle: 0.7, dwell: 2.4)
        lockHover = false

        previewLevel = nil
        AppModel.shared.settings.voiceEnabled = false
        AppModel.shared.session.setHovering(false)
        AppModel.shared.session.scroll.reset()
        AppModel.shared.settings.floating = true
        await mark("floating", settle: 1.25, dwell: 2.6)

        previewLevel = nil
        AppModel.shared.settings.floating = false
        AppModel.shared.settings.voiceEnabled = true
        AppModel.shared.session.stop(restoreEditor: true)
        await mark("editor-cues", settle: 1.5, dwell: 2.4)

        // The SwiftUI Settings scene did not come forward under the CI window
        // server. Host the same SettingsView so each tab can be photographed.
        showSettings(.prompter)
        await mark("settings-prompter", settle: 0.8, dwell: 2.2)
        showSettings(.voice)
        await mark("settings-voice", settle: 0.45, dwell: 2.2)
        showSettings(.shortcuts)
        await mark("settings-shortcuts", settle: 0.45, dwell: 2.2)
        showSettings(.general)
        await mark("settings-privacy", settle: 0.45, dwell: 2.2)
        settingsWindow?.orderOut(nil)

        AppModel.shared.showEditor()
        await mark("menu-bar", settle: 0.4, dwell: 6.0)

        write("done", name: "ready")
        await pause(0.4)
        NSApp.terminate(nil)
    }

    private func mark(_ name: String, settle: Double, dwell: Double) async {
        await pause(settle)
        CaptureVisibility.applyToAllWindows()
        write(geometry(for: name), name: "\(name).txt")
        write(name, name: "ready")
        fputs("tour \(name)\n", stdout)
        fflush(stdout)
        await pause(dwell)
    }

    private func write(_ text: String, name: String) {
        let url = directory.appendingPathComponent(name)
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func geometry(for state: String) -> String {
        let screens = NSScreen.screens.enumerated().map { index, screen in
            let menu = max(0, screen.frame.maxY - screen.visibleFrame.maxY)
            let notch: String
            if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                let gap = right.minX - left.maxX
                notch = "auxiliary gap \(gap) (notch \(gap > 24 ? "yes" : "no"))"
            } else {
                notch = "no auxiliary top areas, so the panel is notchless"
            }
            return "screen \(index) frame \(screen.frame) visible \(screen.visibleFrame) menuBar \(menu) \(notch)"
        }.joined(separator: "\n")
        let prompter = NSApp.windows.first { $0.identifier?.rawValue == "eyeline.prompter" }
        let editor = NSApp.windows.first { $0.identifier?.rawValue == "eyeline.editor" }
        return """
        state \(state)
        \(screens)
        prompter \(prompter.map { "\($0.frame)" } ?? "hidden")
        editor \(editor.map { "\($0.frame)" } ?? "hidden")
        floating \(AppModel.shared.settings.floating)
        """
    }

    private func showSettings(_ section: SettingsSection) {
        settingsSection = section
        settingsTab = section.rawValue
        let host: NSHostingView<AnyView>
        if let existing = settingsWindow?.contentView as? NSHostingView<AnyView> {
            host = existing
        } else {
            host = NSHostingView(rootView: AnyView(SettingsView().environment(AppModel.shared)))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 920, height: 680),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "Settings"
            window.contentView = host
            window.isReleasedWhenClosed = false
            window.level = .floating
            window.center()
            CaptureVisibility.apply(to: window)
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
