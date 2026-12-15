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
        Button("Stop Prompter") {
            model.session.stop()
        }
        Button("Pause or Play") {
            model.session.pauseOrResume()
        }
        Button("Restart") {
            model.session.restart()
        }
        Divider()
        Button(model.settings.floating ? "Use Notch" : "Floating Window") {
            model.settings.floating.toggle()
        }
        Button("Settings…") {
            model.showSettings()
        }
        Button("Welcome…") {
            NSApp.activate()
            NotificationCenter.default.post(name: .eyelineShowOnboarding, object: nil)
            NSApp.windows.first { $0.identifier?.rawValue == "eyeline.editor" }?.makeKeyAndOrderFront(nil)
        }
        Divider()
        Button("Quit Eyeline") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
