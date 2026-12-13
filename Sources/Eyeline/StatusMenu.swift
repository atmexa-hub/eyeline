import AppKit
import SwiftUI

struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let presenting = AppModel.shared.session.isPresenting
        Image(systemName: presenting ? "eye.fill" : "eye")
            .onReceive(NotificationCenter.default.publisher(for: .eyelineShowEditor)) { _ in
                NSApp.activate()
                openWindow(id: "editor")
            }
            .onReceive(NotificationCenter.default.publisher(for: .eyelineShowSettings)) { _ in
                NSApp.activate()
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
    }
}

struct StatusMenu: View {
    @Environment(\.openWindow) private var openWindow
    private var model: AppModel { AppModel.shared }

    var body: some View {
        Button("Open Editor") {
            NSApp.activate()
            openWindow(id: "editor")
        }
        if let title = model.scripts.selected?.title, !title.isEmpty {
            Text(title)
        }
        Button(model.session.isRunning ? "Stop Prompter" : "Start Prompter") {
            model.session.toggle()
        }
        Button(model.session.latchedPause ? "Resume" : "Pause") {
            model.session.pauseOrResume()
        }
        .disabled(!model.session.isPresenting)
        Divider()
        Button(model.settings.floating ? "Use Notch" : "Floating Window") {
            model.settings.floating.toggle()
        }
        Button(model.session.phase == .collapsed ? "Expand" : "Collapse") {
            if model.session.phase == .collapsed {
                model.session.expand()
            } else {
                model.session.collapse()
            }
        }
        .disabled(model.session.phase != .live && model.session.phase != .collapsed)
        Button("Settings…") {
            model.showSettings()
        }
        Divider()
        Button("Quit Eyeline") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
