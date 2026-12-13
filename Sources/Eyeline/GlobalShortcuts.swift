import AppKit
import Carbon.HIToolbox
import EyelineCore
import Observation

@MainActor
@Observable
final class GlobalShortcuts {
    static let shared = GlobalShortcuts()

    struct Spec: Identifiable {
        let id: UInt32
        let name: String
        let detail: String
        var chord: KeyChord
        var installed = false

        var keys: [String] { KeyLabels.symbols(for: chord) }
    }

    private(set) var specs: [Spec] = []
    private var refs: [EventHotKeyRef?] = []
    private var installedHandler = false

    private init() {
        specs = Self.makeSpecs(.default)
    }

    func install() {
        sync(AppModel.shared.settings.shortcuts)
    }

    func sync(_ map: ShortcutMap) {
        if !installedHandler {
            var spec = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &spec, nil, nil)
            installedHandler = true
        }
        for ref in refs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        refs.removeAll()
        specs = Self.makeSpecs(map)
        let signature: OSType = 0x4559_4C4E
        for index in specs.indices {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                specs[index].chord.keyCode,
                specs[index].chord.modifiers,
                EventHotKeyID(signature: signature, id: specs[index].id),
                GetApplicationEventTarget(),
                0,
                &ref
            )
            specs[index].installed = status == noErr
            refs.append(ref)
        }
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
        default: break
        }
    }

    private static func makeSpecs(_ map: ShortcutMap) -> [Spec] {
        [
            Spec(id: 1, name: "Start or pause", detail: "Starts from the editor. While live, pauses until you press it again. During the countdown, skips ahead.", chord: map.startPause),
            Spec(id: 2, name: "Faster", detail: "Steps the scroll speed up.", chord: map.faster),
            Spec(id: 3, name: "Slower", detail: "Steps the scroll speed down.", chord: map.slower),
            Spec(id: 4, name: "Next cue", detail: "Jumps to the next section.", chord: map.nextCue),
            Spec(id: 5, name: "Previous cue", detail: "Jumps to the previous section.", chord: map.previousCue),
            Spec(id: 6, name: "Show or hide", detail: "Opens the prompter, or closes it and brings the editor back.", chord: map.showHide),
        ]
    }
}

enum KeyLabels {
    static func symbols(for chord: KeyChord) -> [String] {
        var keys: [String] = []
        if chord.modifiers & 0x1000 != 0 { keys.append("⌃") }
        if chord.modifiers & 0x0800 != 0 { keys.append("⌥") }
        if chord.modifiers & 0x0200 != 0 { keys.append("⇧") }
        if chord.modifiers & 0x0100 != 0 { keys.append("⌘") }
        keys.append(name(of: chord.keyCode))
        return keys
    }

    static func name(of code: UInt32) -> String {
        switch code {
        case 49: return "Space"
        case 36: return "↩"
        case 53: return "⎋"
        case 48: return "⇥"
        case 51: return "⌫"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default:
            if let letter = letters[code] { return letter }
            return "Key \(code)"
        }
    }

    static func chord(from event: NSEvent) -> KeyChord? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.isEmpty || event.keyCode == 53 { return nil }
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= 0x1000 }
        if flags.contains(.option) { modifiers |= 0x0800 }
        if flags.contains(.shift) { modifiers |= 0x0200 }
        if flags.contains(.command) { modifiers |= 0x0100 }
        guard modifiers != 0 else { return nil }
        return KeyChord(keyCode: UInt32(event.keyCode), modifiers: modifiers)
    }

    private static let letters: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
        20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8",
        29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L", 38: "J", 39: "'",
        40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 50: "`",
    ]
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
