import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct EyelineApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Eyeline", id: "editor") {
            EditorView()
                .environment(AppModel.shared)
                .frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1100, height: 720)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            EyelineCommands()
        }

        Settings {
            SettingsView()
                .environment(AppModel.shared)
        }

        MenuBarExtra {
            StatusMenu()
                .environment(AppModel.shared)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.menu)
    }
}

struct EyelineCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Script") { AppModel.shared.scripts.newScript() }
                .keyboardShortcut("n")
            Button("Duplicate Script") { AppModel.shared.scripts.duplicateSelected() }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Button("Delete Script") {
                if let id = AppModel.shared.scripts.selectedID {
                    AppModel.shared.scripts.confirmDelete(id)
                }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            Divider()
            Button("Import…") { importScript() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Export…") { AppModel.shared.scripts.exportSelected() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Divider()
            Button("Welcome to Eyeline") {
                NotificationCenter.default.post(name: .eyelineShowOnboarding, object: nil)
            }
        }

        CommandMenu("Prompter") {
            Button("Start") { AppModel.shared.session.start() }
                .keyboardShortcut(.return, modifiers: .command)
            Button("Pause or Resume") { AppModel.shared.session.pauseOrResume() }
            Button("Stop") { AppModel.shared.session.stop() }
                .keyboardShortcut(.escape, modifiers: .command)
            Divider()
            Button("Next Cue") { AppModel.shared.session.nextCue() }
            Button("Previous Cue") { AppModel.shared.session.previousCue() }
            Divider()
            Button("Faster") { AppModel.shared.session.faster() }
            Button("Slower") { AppModel.shared.session.slower() }
            Divider()
            Toggle("Floating Window", isOn: AppModel.shared.binding(\.floating))
                .keyboardShortcut("f", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .systemServices) { }
    }

    private func importScript() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            .plainText,
            .utf8PlainText,
            .rtf,
            .pdf,
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText,
            UTType(filenameExtension: "txt") ?? .plainText,
            UTType(filenameExtension: "docx") ?? .data,
        ]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        AppModel.shared.scripts.importFile(at: url)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = PrompterController.shared
        GlobalShortcuts.shared.install()
        if ProcessInfo.processInfo.arguments.contains("--tour") {
            TourDriver.shared.run()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            AppModel.shared.showEditor()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.session.stop(restoreEditor: false)
        AppModel.shared.scripts.saveNow()
    }
}
