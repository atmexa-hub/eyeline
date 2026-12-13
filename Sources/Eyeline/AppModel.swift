import AppKit
import EyelineCore
import Foundation
import Observation
import SwiftUI

extension Notification.Name {
    static let eyelineShowEditor = Notification.Name("eyeline.showEditor")
    static let eyelineShowSettings = Notification.Name("eyeline.showSettings")
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var settings: PrompterSettings {
        didSet {
            persistSettings()
            PrompterController.instance?.settingsChanged()
            if settings.shortcuts != oldValue.shortcuts {
                GlobalShortcuts.shared.sync(settings.shortcuts)
            }
            if settings.hideFromCapture != oldValue.hideFromCapture {
                CaptureVisibility.applyToAllWindows()
            }
            if settings.launchAtLogin != oldValue.launchAtLogin {
                LoginItem.setEnabled(settings.launchAtLogin)
            }
        }
    }

    let scripts: ScriptStore
    let session: PrompterSession

    private static let settingsKey = "eyeline.settings.v1"

    private init() {
        var loaded = Self.loadSettings()
        loaded.sanitize()
        settings = loaded
        scripts = ScriptStore()
        session = PrompterSession()
        scripts.load()
    }

    func showEditor() {
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "eyeline.editor" }) {
            window.makeKeyAndOrderFront(nil)
            return
        }
        NotificationCenter.default.post(name: .eyelineShowEditor, object: nil)
    }

    func showSettings() {
        NSApp.activate()
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NotificationCenter.default.post(name: .eyelineShowSettings, object: nil)
    }

    func openMicrophonePrivacy() {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Microphone",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone",
        ]
        for candidate in candidates {
            guard let url = URL(string: candidate) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
    }

    func binding<Value>(_ keyPath: WritableKeyPath<PrompterSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: keyPath] },
            set: { self.settings[keyPath: keyPath] = $0 }
        )
    }

    private func persistSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: Self.settingsKey)
    }

    private static func loadSettings() -> PrompterSettings {
        guard
            let data = UserDefaults.standard.data(forKey: settingsKey),
            let decoded = try? JSONDecoder().decode(PrompterSettings.self, from: data)
        else {
            return .default
        }
        return decoded
    }
}
