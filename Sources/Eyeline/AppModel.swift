import AppKit
import EyelineCore
import Foundation
import Observation
import SwiftUI

extension Notification.Name {
    static let eyelineShowEditor = Notification.Name("eyeline.showEditor")
    static let eyelineShowSettings = Notification.Name("eyeline.showSettings")
    static let eyelineShowOnboarding = Notification.Name("eyeline.showOnboarding")
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var settings: PrompterSettings {
        didSet {
            persistSettings()
            PrompterController.instance?.settingsChanged()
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
        let args = ProcessInfo.processInfo.arguments
        let env = ProcessInfo.processInfo.environment
        if args.contains("--uitest") || env["EYELINE_UITEST"] == "1" {
            UserDefaults.standard.set(true, forKey: "eyeline.onboarding.done")
            settings.countdownSeconds = 2
            settings.scrollMode = .manual
            settings.voiceEnabled = false
            settings.hideFromCapture = false
            if let width = Self.uitestNumber(flag: "--uitest-width", args: args, env: env["EYELINE_UITEST_WIDTH"]) {
                settings.width = width
            }
            if let height = Self.uitestNumber(flag: "--uitest-height", args: args, env: env["EYELINE_UITEST_HEIGHT"]) {
                settings.height = height
            }
            if let index = scripts.scripts.indices.first {
                scripts.scripts[index].title = "UI Test"
                scripts.scripts[index].body = "OPENING\nSecond row stays below the marker.\nThird row is further down.\nFourth row is not the start."
                scripts.selectedID = scripts.scripts[index].id
            }
        }
    }

    private static func uitestNumber(flag: String, args: [String], env: String?) -> Double? {
        if let env, let value = Double(env) { return value }
        if let index = args.firstIndex(of: flag), index + 1 < args.count, let value = Double(args[index + 1]) {
            return value
        }
        return nil
    }

    func showEditor() {
        NSApp.activate()
        if let window = NSApp.windows.first(where: {
            $0.identifier?.rawValue == "eyeline.editor" || $0.title == "Eyeline"
        }) {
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
