import AppKit
import Carbon.HIToolbox

@MainActor
final class GlobalShortcuts {
    static let shared = GlobalShortcuts()

    struct Spec: Identifiable {
        let id: UInt32
        let name: String
        let detail: String
        let keys: [String]
        let keyCode: UInt32
        let modifiers: UInt32
        var installed = false
    }

    private(set) var specs: [Spec] = []
    private var refs: [EventHotKeyRef?] = []
    private var installedHandler = false

    private init() {
        let modifiers = UInt32(controlKey) | UInt32(optionKey)
        specs = [
            Spec(id: 1, name: "Start or pause", detail: "Starts from the editor. While live, pauses until you press it again. During the countdown, skips ahead.", keys: ["⌃", "⌥", "Space"], keyCode: UInt32(kVK_Space), modifiers: modifiers),
            Spec(id: 2, name: "Faster", detail: "Steps the scroll speed up.", keys: ["⌃", "⌥", "↑"], keyCode: UInt32(kVK_UpArrow), modifiers: modifiers),
            Spec(id: 3, name: "Slower", detail: "Steps the scroll speed down.", keys: ["⌃", "⌥", "↓"], keyCode: UInt32(kVK_DownArrow), modifiers: modifiers),
            Spec(id: 4, name: "Next cue", detail: "Jumps to the next section.", keys: ["⌃", "⌥", "→"], keyCode: UInt32(kVK_RightArrow), modifiers: modifiers),
            Spec(id: 5, name: "Previous cue", detail: "Jumps to the previous section.", keys: ["⌃", "⌥", "←"], keyCode: UInt32(kVK_LeftArrow), modifiers: modifiers),
            Spec(id: 6, name: "Show or hide", detail: "Opens the prompter, or closes it and brings the editor back.", keys: ["⌃", "⌥", "P"], keyCode: UInt32(kVK_ANSI_P), modifiers: modifiers),
        ]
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
