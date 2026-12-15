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
        PrompterStatusItem.shared.install()
        if ProcessInfo.processInfo.arguments.contains("--tour") {
            TourDriver.shared.run()
        }
        let env = ProcessInfo.processInfo.environment
        let uitest = ProcessInfo.processInfo.arguments.contains("--uitest") || env["EYELINE_UITEST"] == "1"
        guard uitest else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            for window in NSApp.windows {
                window.sharingType = .readOnly
                window.orderFrontRegardless()
            }
            let hasEditor = NSApp.windows.contains {
                $0.title == "Eyeline" || $0.identifier?.rawValue == "eyeline.editor"
            }
            if !hasEditor {
                let host = NSHostingView(rootView: EditorView().environment(AppModel.shared))
                let window = NSWindow(
                    contentRect: NSRect(x: 80, y: 80, width: 1100, height: 720),
                    styleMask: [.titled, .closable, .miniaturizable, .resizable],
                    backing: .buffered,
                    defer: false
                )
                window.title = "Eyeline"
                window.identifier = NSUserInterfaceItemIdentifier("eyeline.editor")
                window.contentView = host
                window.sharingType = .readOnly
                window.makeKeyAndOrderFront(nil)
            }
            Self.noteWindows()
        }
    }

    private static func noteWindows() {
        let args = ProcessInfo.processInfo.arguments.joined(separator: " ")
        let env = ProcessInfo.processInfo.environment
        var lines = [
            "args \(args)",
            "uitest \(env["EYELINE_UITEST"] ?? "-")",
            "capture \(env["EYELINE_CAPTURE_VISIBLE"] ?? "-")",
        ]
        for window in NSApp.windows {
            lines.append("window title=\(window.title) id=\(window.identifier?.rawValue ?? "-") sharing=\(window.sharingType.rawValue) visible=\(window.isVisible)")
        }
        try? lines.joined(separator: "\n").write(toFile: "/tmp/eyeline-windows.txt", atomically: true, encoding: .utf8)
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

@MainActor
final class PrompterStatusItem: NSObject, NSMenuDelegate {
    static let shared = PrompterStatusItem()

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    func install() {
        item.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Eyeline")
        item.button?.setAccessibilityIdentifier("eyeline.status")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    nonisolated func menuWillOpen(_ menu: NSMenu) {
        nonisolated(unsafe) let opened = menu
        MainActor.assumeIsolated {
            opened.removeAllItems()
            opened.addItem(self.actionItem("Stop Prompter", #selector(self.stop)))
            opened.addItem(self.actionItem("Pause or Play", #selector(self.pause)))
            opened.addItem(self.actionItem("Restart", #selector(self.restart)))
            opened.addItem(.separator())
            opened.addItem(self.actionItem("Open Editor", #selector(self.openEditor)))
            opened.addItem(self.actionItem("Quit Eyeline", #selector(self.quit)))
        }
    }

    private func actionItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc nonisolated private func stop() { MainActor.assumeIsolated { AppModel.shared.session.stop() } }
    @objc nonisolated private func pause() { MainActor.assumeIsolated { AppModel.shared.session.pauseOrResume() } }
    @objc nonisolated private func restart() { MainActor.assumeIsolated { AppModel.shared.session.restart() } }
    @objc nonisolated private func openEditor() { MainActor.assumeIsolated { AppModel.shared.showEditor() } }
    @objc nonisolated private func quit() { MainActor.assumeIsolated { NSApp.terminate(nil) } }
}
