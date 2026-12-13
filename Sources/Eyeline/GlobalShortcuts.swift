import AppKit
import Carbon.HIToolbox
import EyelineCore
import Foundation

enum ShortcutCodec {
    nonisolated static func carbon(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var value: UInt32 = 0
        if flags.contains(.command) { value |= UInt32(cmdKey) }
        if flags.contains(.option) { value |= UInt32(optionKey) }
        if flags.contains(.control) { value |= UInt32(controlKey) }
        if flags.contains(.shift) { value |= UInt32(shiftKey) }
        return value
    }

    nonisolated static func symbols(keyCode: UInt32, modifiers: UInt32) -> [String] {
        var keys: [String] = []
        if modifiers & UInt32(controlKey) != 0 { keys.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { keys.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { keys.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { keys.append("⌘") }
        keys.append(name(for: keyCode))
        return keys
    }

    nonisolated static func name(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "Return"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_Escape: return "Esc"
        case kVK_Tab: return "Tab"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_F: return "F"
        default:
            if let scalar = UnicodeScalar(keyCode), keyCode >= 65, keyCode <= 90 {
                return String(Character(scalar))
            }
            return "Key \(keyCode)"
        }
    }
}

@MainActor
@Observable
final class ShortcutRecorder {
    static let shared = ShortcutRecorder()

    var action: String?
    var message = ""
    private var monitor: Any?

    private init() {}

    func begin(_ action: String) {
        cancel()
        self.action = action
        message = "Press a shortcut. Escape cancels."
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let code = UInt32(event.keyCode)
            let modifiers = ShortcutCodec.carbon(from: event.modifierFlags)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if code == UInt32(kVK_Escape) {
                        ShortcutRecorder.shared.cancel()
                    } else {
                        ShortcutRecorder.shared.commit(keyCode: code, modifiers: modifiers)
                    }
                }
            }
            return nil
        }
    }

    func cancel() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        action = nil
    }

    func commit(keyCode: UInt32, modifiers: UInt32) {
        guard let action else { return }
        guard modifiers != 0 else {
            message = "Add Control, Option, Command, or Shift."
            return
        }
        var saved = AppModel.shared.settings.customShortcuts.filter { $0.action != action }
        saved.append(SavedShortcut(action: action, keyCode: keyCode, modifiers: modifiers))
        AppModel.shared.settings.customShortcuts = saved
        GlobalShortcuts.shared.reinstall()
        message = ""
        cancel()
    }
}

@MainActor
final class GlobalShortcuts {
    static let shared = GlobalShortcuts()

    struct Spec: Identifiable {
        let id: UInt32
        let action: String
        let name: String
        let detail: String
        var keys: [String]
        var keyCode: UInt32
        var modifiers: UInt32
        var installed = false
    }

    private(set) var specs: [Spec] = []
    private var defaults: [Spec] = []
    private var refs: [EventHotKeyRef?] = []
    private var installedHandler = false

    private init() {
        let modifiers = UInt32(controlKey) | UInt32(optionKey)
        defaults = [
            Spec(id: 1, action: "start", name: "Start or pause", detail: "Starts from the editor. While live, pauses until you press it again. During the countdown, skips ahead.", keys: ["⌃", "⌥", "Space"], keyCode: UInt32(kVK_Space), modifiers: modifiers),
            Spec(id: 2, action: "faster", name: "Faster", detail: "Steps the scroll speed up.", keys: ["⌃", "⌥", "↑"], keyCode: UInt32(kVK_UpArrow), modifiers: modifiers),
            Spec(id: 3, action: "slower", name: "Slower", detail: "Steps the scroll speed down.", keys: ["⌃", "⌥", "↓"], keyCode: UInt32(kVK_DownArrow), modifiers: modifiers),
            Spec(id: 4, action: "next", name: "Next cue", detail: "Jumps to the next section.", keys: ["⌃", "⌥", "→"], keyCode: UInt32(kVK_RightArrow), modifiers: modifiers),
            Spec(id: 5, action: "previous", name: "Previous cue", detail: "Jumps to the previous section.", keys: ["⌃", "⌥", "←"], keyCode: UInt32(kVK_LeftArrow), modifiers: modifiers),
            Spec(id: 6, action: "toggle", name: "Show or hide", detail: "Opens the prompter, or closes it and brings the editor back.", keys: ["⌃", "⌥", "P"], keyCode: UInt32(kVK_ANSI_P), modifiers: modifiers),
            Spec(id: 7, action: "stop", name: "Stop prompter", detail: "Closes the prompter from any app and leaves the dashboard.", keys: ["⌘", "⇧", "."], keyCode: UInt32(kVK_ANSI_Period), modifiers: UInt32(cmdKey) | UInt32(shiftKey)),
        ]
        specs = defaults
    }

    func install() {
        if !installedHandler {
            var spec = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &spec, nil, nil)
            installedHandler = true
        }
        guard refs.isEmpty else { return }
        applyOverrides()
        let signature: OSType = 0x4559_4C4E
        for index in specs.indices {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                specs[index].keyCode,
                specs[index].modifiers,
                EventHotKeyID(signature: signature, id: specs[index].id),
                GetApplicationEventTarget(),
                0,
                &ref
            )
            specs[index].installed = status == noErr
            refs.append(ref)
        }
    }

    func reinstall() {
        for ref in refs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        refs.removeAll()
        specs = defaults
        install()
    }

    func reset(_ action: String) {
        var saved = AppModel.shared.settings.customShortcuts
        saved.removeAll { $0.action == action }
        AppModel.shared.settings.customShortcuts = saved
        reinstall()
    }

    func handle(id: UInt32) {
        let session = AppModel.shared.session
        switch id {
        case 1: session.pauseOrResume()
        case 2: session.faster()
        case 3: session.slower()
        case 4: session.nextCue()
        case 5: session.previousCue()
        case 6: session.toggle()
        case 7: session.stop()
        default: break
        }
    }

    private func applyOverrides() {
        let saved = AppModel.shared.settings.customShortcuts
        for index in specs.indices {
            guard let match = saved.first(where: { $0.action == specs[index].action }) else { continue }
            specs[index].keyCode = match.keyCode
            specs[index].modifiers = match.modifiers
            specs[index].keys = ShortcutCodec.symbols(keyCode: match.keyCode, modifiers: match.modifiers)
        }
    }
}

private let hotKeyHandler: EventHandlerUPP = { _, event, _ -> OSStatus in
    guard let event else { return noErr }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    if status == noErr {
        let ident = hotKeyID.id
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                GlobalShortcuts.shared.handle(id: ident)
            }
        }
    }
    return noErr
}
