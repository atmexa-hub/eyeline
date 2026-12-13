import AppKit
import EyelineCore
import SwiftUI

@MainActor
final class PrompterController: NSObject, NSWindowDelegate {
    static private(set) var instance: PrompterController?

    static var shared: PrompterController {
        if let instance { return instance }
        let created = PrompterController()
        instance = created
        return created
    }

    private var panel: PrompterPanel?
    private var container: PrompterContainer?
    private let pump = FramePump()
    private var anchor: ScreenAnchor?
    private var closing = false
    private var resizing = false
    private var moving = false
    private var chromeKey = ""
    private var appliedMicrophone = ""
    private var chromeCoolAt: Date?
    private var globalMouse: Any?
    private var localMouse: Any?
    private var globalKeys: Any?
    private var localKeys: Any?
    var logicalFrame: CGRect = .zero

    private var xSpring = DampedSpring(value: 0, response: 0.42, dampingFraction: 0.84)
    private var ySpring = DampedSpring(value: 0, response: 0.42, dampingFraction: 0.84)
    private var wSpring = DampedSpring(value: 680, response: 0.42, dampingFraction: 0.84)
    private var hSpring = DampedSpring(value: 300, response: 0.42, dampingFraction: 0.84)
    private var topSpring = DampedSpring(value: 20, response: 0.4, dampingFraction: 0.84)
    private var bottomSpring = DampedSpring(value: 32, response: 0.4, dampingFraction: 0.84)

    private var session: PrompterSession { AppModel.shared.session }
    private var settings: PrompterSettings {
        get { AppModel.shared.settings }
        set { AppModel.shared.settings = newValue }
    }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main,
            using: Self.screenParametersChanged
        )
        installMonitors()
    }

    /// NotificationCenter invokes this on the main queue. Keep it nonisolated so the call itself is not a main-actor hop.
    private nonisolated static func screenParametersChanged(_: Notification) {
        MainActor.assumeIsolated {
            PrompterController.instance?.syncTargets()
        }
    }

    func presentationBegan(hidingEditor: Bool = true) {
        closing = false
        guard let screen = chooseScreen() else { return }
        anchor = ScreenAnchor(screen: screen)
        ensureWindow()
        guard let panel, let anchor else { return }
        let pill = pillFrame(on: anchor)
        remember(pill)
        panel.setFrame(pill, display: false)
        panel.alphaValue = 1
        snap(to: pill, top: pill.height / 2, bottom: pill.height / 2)
        updateChrome(force: true)
        panel.orderFrontRegardless()
        syncTargets()
        pump.start()
        if hidingEditor {
            NSApp.windows.first { $0.identifier?.rawValue == "eyeline.editor" }?.orderOut(nil)
        }
    }

    func presentationEnded() {
        closing = true
        session.setHovering(false)
        guard let anchor else {
            hide()
            return
        }
        let pill = pillFrame(on: anchor)
        xSpring.target = pill.origin.x
        ySpring.target = pill.origin.y
        wSpring.target = pill.width
        hSpring.target = pill.height
        topSpring.target = pill.height / 2
        bottomSpring.target = pill.height / 2
        updateChrome(force: true)
        pump.start()
    }

    func syncTargets() {
        if let screen = chooseScreen() {
            anchor = ScreenAnchor(screen: screen)
        }
        guard session.isPresenting || closing, let anchor else { return }
        let frame: CGRect
        let top: CGFloat
        let bottom: CGFloat
        let floating = settings.floating && session.phase == .live && !session.collapsed
        if closing {
            frame = pillFrame(on: anchor)
            top = frame.height / 2
            bottom = frame.height / 2
        } else if session.collapsed {
            frame = tabFrame(on: anchor)
            top = frame.height / 2
            bottom = frame.height / 2
        } else if floating {
            frame = floatingFrame(on: anchor)
            top = 22
            bottom = 22
        } else if session.countdownValue != nil {
            frame = countdownFrame(on: anchor)
            top = anchor.hasNotch ? 0 : 22
            bottom = 40
        } else {
            frame = notchFrame(on: anchor)
            top = anchor.hasNotch ? 0 : 18
            bottom = 32
        }
        xSpring.target = frame.origin.x
        ySpring.target = frame.origin.y
        wSpring.target = frame.width
        hSpring.target = frame.height
        topSpring.target = top
        bottomSpring.target = bottom
        updateChrome(force: false)
        if reduceMotion {
            snap(to: frame, top: top, bottom: bottom)
            applyFrame(force: true)
        }
        pump.start()
    }

    func settingsChanged() {
        let microphone = settings.microphoneID
        if microphone != appliedMicrophone {
            appliedMicrophone = microphone
            VoiceMonitor.shared.restartIfRunning()
        }
        guard !resizing, !moving else { return }
        syncTargets()
    }

    func beginResize(edges: ResizeEdges, start: CGRect, mouse: CGPoint) {
        resizing = true
        container?.resizeDrag = ResizeDrag(edges: edges, start: start, mouse: mouse)
    }

    func dragResize(to mouse: CGPoint) {
        guard let drag = container?.resizeDrag, let anchor else { return }
        let dx = mouse.x - drag.mouse.x
        let dy = mouse.y - drag.mouse.y
        var frame = drag.start
        let floating = settings.floating && session.phase == .live
        if floating {
            if drag.edges.contains(.right) { frame.size.width = drag.start.width + dx }
            if drag.edges.contains(.left) {
                frame.size.width = drag.start.width - dx
                frame.origin.x = drag.start.origin.x + dx
            }
            if drag.edges.contains(.top) { frame.size.height = drag.start.height + dy }
            if drag.edges.contains(.bottom) {
                frame.size.height = drag.start.height - dy
                frame.origin.y = drag.start.origin.y + dy
            }
            frame = fitted(frame, on: anchor, floating: true)
        } else {
            var width = drag.start.width
            var height = drag.start.height
            if drag.edges.contains(.left) && !drag.edges.contains(.right) {
                width = drag.start.width - dx
            } else if drag.edges.contains(.right) {
                width = drag.start.width + dx
            }
            if drag.edges.contains(.bottom) {
                height = drag.start.height - dy
            }
            frame.size = CGSize(width: width, height: height)
            frame = fitted(frame, on: anchor, floating: false)
        }
        var next = settings
        next.width = Double(frame.width)
        next.height = Double(frame.height)
        if floating {
            next.floatingX = Double(frame.origin.x)
            next.floatingY = Double(frame.origin.y)
        }
        settings = next
        snap(to: frame, top: topSpring.target, bottom: bottomSpring.target)
        remember(frame)
        panel?.setFrame(frame, display: true)
        panel?.invalidateShadow()
    }

    private var grabOffset: CGPoint?

    /// Drags the panel by its background. A notch panel detaches into a floating window; dropping it on the camera docks it again.
    func dragFromBackground(mouse: CGPoint) {
        guard session.phase == .live, !session.collapsed, !closing else { return }
        moving = true
        if grabOffset == nil {
            grabOffset = CGPoint(x: mouse.x - logicalFrame.origin.x, y: mouse.y - logicalFrame.origin.y)
        }
        guard let grabOffset else { return }
        var frame = logicalFrame
        frame.origin = CGPoint(x: mouse.x - grabOffset.x, y: mouse.y - grabOffset.y)
        if let anchor {
            frame = fitted(frame, on: anchor, floating: true)
        }
        let magnet = dockZone(contains: frame)
        if session.dockMagnet != magnet {
            session.dockMagnet = magnet
        }
        var next = settings
        next.floating = true
        next.floatingX = Double(frame.origin.x)
        next.floatingY = Double(frame.origin.y)
        settings = next
        snap(to: frame, top: 22, bottom: 22)
        remember(frame)
        panel?.setFrame(frame, display: true)
    }

    func endBackgroundDrag() {
        let dock = session.dockMagnet
        grabOffset = nil
        session.dockMagnet = false
        moving = false
        if dock {
            var next = settings
            next.floating = false
            settings = next
            syncTargets()
        }
    }

    private func dockZone(contains frame: CGRect) -> Bool {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? anchor?.screen
        guard let screen else { return false }
        let nearTop = frame.maxY >= screen.frame.maxY - 36
        let nearCenter = abs(frame.midX - screen.frame.midX) < 220
        return nearTop && nearCenter
    }

    func moveFloating(to origin: CGPoint) {
        guard settings.floating, session.phase == .live, !session.collapsed, !closing else { return }
        moving = true
        defer { moving = false }
        var frame = logicalFrame
        frame.origin = origin
        if let anchor {
            frame = fitted(frame, on: anchor, floating: true)
        }
        var next = settings
        next.floatingX = Double(frame.origin.x)
        next.floatingY = Double(frame.origin.y)
        settings = next
        snap(to: frame, top: topSpring.target, bottom: bottomSpring.target)
        remember(frame)
        panel?.setFrame(frame, display: true)
    }

    func endResize() {
        container?.resizeDrag = nil
        resizing = false
        panel?.invalidateShadow()
    }

    func handleScroll(delta: CGFloat, precise: Bool, inverted: Bool, phaseRaw: UInt, momentumRaw: UInt) {
        guard session.phase == .live else { return }
        var points = precise ? delta : delta * 16
        if inverted == false {
            points = -points
        }
        if settings.invertTrackpad {
            points = -points
        }
        let phase = NSEvent.Phase(rawValue: phaseRaw)
        let momentum = NSEvent.Phase(rawValue: momentumRaw)
        let momentumEnded = momentum.contains(.ended) || momentum.contains(.cancelled)
        let gestureEnded = phase.contains(.ended) || phase.contains(.cancelled)
        let momentumPending = !momentum.isEmpty && !momentumEnded
        let ended = momentumEnded || (gestureEnded && !momentumPending)
        session.noteWheel(delta: Double(points), ended: ended)
    }

    fileprivate func tick(_ dt: Double) {
        guard session.isPresenting || closing else {
            pump.stop()
            return
        }
        if !closing {
            session.tick(dt: dt)
            trackPointer()
            refreshStrip()
        }
        if !resizing && !moving {
            if reduceMotion {
                xSpring.snap(to: xSpring.target)
                ySpring.snap(to: ySpring.target)
                wSpring.snap(to: wSpring.target)
                hSpring.snap(to: hSpring.target)
                topSpring.snap(to: topSpring.target)
                bottomSpring.snap(to: bottomSpring.target)
            } else {
                xSpring.step(dt)
                ySpring.step(dt)
                wSpring.step(dt)
                hSpring.step(dt)
                topSpring.step(dt)
                bottomSpring.step(dt)
            }
            applyFrame(force: false)
        }
        let settled = xSpring.settled && ySpring.settled && wSpring.settled && hSpring.settled && topSpring.settled && bottomSpring.settled
        if closing && settled {
            hide()
        }
    }

    private func applyFrame(force: Bool) {
        guard let panel else { return }
        let frame = CGRect(
            x: xSpring.value,
            y: ySpring.value,
            width: max(wSpring.value, 1),
            height: max(hSpring.value, 1)
        ).integral
        remember(frame)
        if force || panel.frame.integral != frame {
            panel.setFrame(frame, display: true)
        }
        if abs(session.topRadius - topSpring.value) > 0.08 {
            session.topRadius = topSpring.value
        }
        if abs(session.bottomRadius - bottomSpring.value) > 0.08 {
            session.bottomRadius = bottomSpring.value
        }
    }

    private func remember(_ panel: CGRect) {
        logicalFrame = panel
        session.panelWidth = Double(panel.width)
        session.panelHeight = Double(panel.height)
    }

    private func hide() {
        closing = false
        panel?.orderOut(nil)
        pump.stop()
        session.setHovering(false)
    }

    private func ensureWindow() {
        guard panel == nil else { return }
        let rect = NSRect(x: 0, y: 0, width: 680, height: 300)
        let created = PrompterPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.becomesKeyOnlyIfNeeded = true
        created.hidesOnDeactivate = false
        created.isReleasedWhenClosed = false
        created.level = .popUpMenu
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = false
        CaptureVisibility.apply(to: created)
        created.isMovable = false
        created.ignoresMouseEvents = false
        created.acceptsMouseMovedEvents = true
        created.title = "Prompter"
        created.identifier = NSUserInterfaceItemIdentifier("eyeline.prompter")
        created.setAccessibilityIdentifier("eyeline.prompter")
        created.titleVisibility = .hidden
        created.titlebarAppearsTransparent = true
        created.isExcludedFromWindowsMenu = true
        created.identifier = NSUserInterfaceItemIdentifier("eyeline.prompter")
        created.delegate = self

        let hosting = PrompterHost(rootView: PrompterScreen())
        hosting.sizingOptions = []
        hosting.appearance = NSAppearance(named: .darkAqua)
        let root = PrompterContainer(hosting: hosting)
        created.contentView = root
        panel = created
        container = root
    }

    private func updateChrome(force: Bool) {
        guard let panel else { return }
        let floating = settings.floating && session.phase == .live && !closing && !session.collapsed
        let key = "\(floating)"
        if !force && key == chromeKey { return }
        chromeKey = key
        var mask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        if floating { mask.insert(.resizable) }
        panel.styleMask = mask
        panel.isMovableByWindowBackground = false
        panel.isMovable = false
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.hasShadow = false
        CaptureVisibility.apply(to: panel)
        panel.invalidateShadow()
    }

    private func installMonitors() {
        guard globalMouse == nil else { return }
        let movement: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        globalMouse = NSEvent.addGlobalMonitorForEvents(matching: movement) { _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { PrompterController.instance?.trackPointer() }
            }
        }
        localMouse = NSEvent.addLocalMonitorForEvents(matching: movement) { event in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { PrompterController.instance?.trackPointer() }
            }
            return event
        }
        let keys: NSEvent.EventTypeMask = [.keyDown]
        globalKeys = NSEvent.addGlobalMonitorForEvents(matching: keys) { event in
            let code = event.keyCode
            let flags = event.modifierFlags
            DispatchQueue.main.async {
                MainActor.assumeIsolated { _ = PrompterController.instance?.handlePromptKey(code: code, flags: flags) }
            }
        }
        localKeys = NSEvent.addLocalMonitorForEvents(matching: keys) { event in
            let code = event.keyCode
            let flags = event.modifierFlags
            let handled = MainActor.assumeIsolated {
                PrompterController.instance?.handlePromptKey(code: code, flags: flags) ?? false
            }
            return handled ? nil : event
        }
    }

    /// Screen-coordinate hit test. A non-activating panel does not get mouseMoved just because it has a tracking area.
    func trackPointer() {
        guard session.phase == .live, let panel, panel.isVisible else {
            if session.chromeHot { session.chromeHot = false }
            return
        }
        let mouse = NSEvent.mouseLocation
        let frame = panel.frame.insetBy(dx: -8, dy: -10)
        guard frame.contains(mouse) else {
            if session.chromeHot { session.chromeHot = false }
            return
        }
        let strip = panel.frame.minY + 76
        let hot = mouse.y <= strip
        if session.chromeHot != hot { session.chromeHot = hot }
    }

    func handlePromptKey(code: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        guard session.isPresenting else { return false }
        let mods = flags.intersection(.deviceIndependentFlagsMask)
        if code == 47, mods.contains(.command), mods.contains(.shift) {
            session.stop()
            return true
        }
        if !mods.intersection([.command, .control, .option]).isEmpty { return false }
        switch code {
        case 53:
            session.stop()
            return true
        case 49:
            session.pauseOrResume()
            return true
        case 15:
            session.restart()
            return true
        default:
            return false
        }
    }

    private func refreshStrip() {
        let wants = session.phase == .live && (session.chromeHot || session.quickSettingsOpen || session.hovering)
        if wants {
            chromeCoolAt = nil
            container?.setStrip(visible: true, paused: session.latchedPause)
            return
        }
        if chromeCoolAt == nil { chromeCoolAt = Date() }
        if let chromeCoolAt, Date().timeIntervalSince(chromeCoolAt) >= 1.5 {
            container?.setStrip(visible: false, paused: session.latchedPause)
        }
    }

    private func chooseScreen() -> NSScreen? {
        if settings.displayID != 0,
           let screen = NSScreen.screens.first(where: { Self.displayID(of: $0) == settings.displayID }) {
            return screen
        }
        if settings.floating, let panel, let screen = panel.screen {
            return screen
        }
        if let editor = NSApp.windows.first(where: { $0.identifier?.rawValue == "eyeline.editor" }),
           let screen = editor.screen {
            return screen
        }
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    static func displayID(of screen: NSScreen) -> Int {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return 0
        }
        return number.intValue
    }

    private func pillFrame(on anchor: ScreenAnchor) -> CGRect {
        let width = max(anchor.notchWidth ?? 168, 156)
        let height = max(anchor.menuBarHeight, 36)
        return CGRect(
            x: anchor.screen.frame.midX - width / 2,
            y: anchor.screen.frame.maxY - height,
            width: width,
            height: height
        ).integral
    }

    private func countdownFrame(on anchor: ScreenAnchor) -> CGRect {
        let size = CGSize(width: 248, height: 172)
        return CGRect(
            x: anchor.screen.frame.midX - size.width / 2,
            y: anchor.screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        ).integral
    }

    private func tabFrame(on anchor: ScreenAnchor) -> CGRect {
        let width: CGFloat = 168
        let height = max(anchor.menuBarHeight, 28) + 16
        return CGRect(
            x: anchor.screen.frame.midX - width / 2,
            y: anchor.screen.frame.maxY - height,
            width: width,
            height: height
        ).integral
    }

    private func notchFrame(on anchor: ScreenAnchor) -> CGRect {
        var frame = CGRect(x: 0, y: 0, width: settings.width, height: settings.height)
        frame = fitted(frame, on: anchor, floating: false)
        return frame
    }

    private func floatingFrame(on anchor: ScreenAnchor) -> CGRect {
        var frame = CGRect(x: 0, y: 0, width: settings.width, height: settings.height)
        if let x = settings.floatingX, let y = settings.floatingY {
            frame.origin = CGPoint(x: x, y: y)
        } else {
            frame.origin = CGPoint(
                x: anchor.screen.visibleFrame.midX - frame.width / 2,
                y: anchor.screen.visibleFrame.midY - frame.height / 2
            )
        }
        return fitted(frame, on: anchor, floating: true)
    }

    private func fitted(_ frame: CGRect, on anchor: ScreenAnchor, floating: Bool) -> CGRect {
        let minWidth: CGFloat = 180
        let minHeight: CGFloat = 120
        let screen = anchor.screen.frame
        let maxWidth = floating ? 1800.0 : max(screen.width - 12, minWidth)
        let maxHeight = floating ? 1400.0 : max(screen.height * 0.92, minHeight)
        let width = min(max(frame.width, minWidth), max(maxWidth, minWidth))
        let height = min(max(frame.height, minHeight), max(maxHeight, minHeight))
        if floating {
            var origin = frame.origin
            let proposed = CGRect(x: origin.x, y: origin.y, width: width, height: height)
            if !NSScreen.screens.contains(where: { $0.frame.intersects(proposed.insetBy(dx: 12, dy: 12)) }) {
                let home = nearestScreen(to: proposed, fallback: anchor.screen).visibleFrame
                origin.x = min(max(origin.x, home.minX), max(home.minX, home.maxX - width))
                origin.y = min(max(origin.y, home.minY), max(home.minY, home.maxY - height))
            }
            return CGRect(x: origin.x, y: origin.y, width: width, height: height).integral
        }
        return CGRect(
            x: screen.midX - width / 2,
            y: screen.maxY - height,
            width: width,
            height: height
        ).integral
    }

    private func nearestScreen(to frame: CGRect, fallback: NSScreen) -> NSScreen {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.min { lhs, rhs in
            let left = hypot(lhs.frame.midX - center.x, lhs.frame.midY - center.y)
            let right = hypot(rhs.frame.midX - center.x, rhs.frame.midY - center.y)
            return left < right
        } ?? fallback
    }

    private func snap(to frame: CGRect, top: CGFloat, bottom: CGFloat) {
        xSpring.snap(to: frame.origin.x)
        ySpring.snap(to: frame.origin.y)
        wSpring.snap(to: frame.width)
        hSpring.snap(to: frame.height)
        topSpring.snap(to: top)
        bottomSpring.snap(to: bottom)
    }

    private var reduceMotion: Bool {
        switch settings.motion {
        case .reduce: true
        case .full: false
        case .system: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    }
}

private struct ScreenAnchor {
    let screen: NSScreen

    var menuBarHeight: CGFloat {
        max(0, screen.frame.maxY - screen.visibleFrame.maxY)
    }

    var notchWidth: CGFloat? {
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return nil }
        let width = right.minX - left.maxX
        return width > 24 ? width : nil
    }

    var hasNotch: Bool { notchWidth != nil }
}

struct ResizeEdges: OptionSet {
    let rawValue: Int
    static let left = ResizeEdges(rawValue: 1 << 0)
    static let right = ResizeEdges(rawValue: 1 << 1)
    static let bottom = ResizeEdges(rawValue: 1 << 2)
    static let top = ResizeEdges(rawValue: 1 << 3)

    var affectsWidth: Bool { contains(.left) || contains(.right) }
    var affectsHeight: Bool { contains(.top) || contains(.bottom) }
}

struct ResizeDrag {
    var edges: ResizeEdges
    var start: CGRect
    var mouse: CGPoint
}

final class PrompterPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        let handled = MainActor.assumeIsolated { () -> Bool in
            let session = AppModel.shared.session
            guard session.phase == .live else { return false }
            switch event.keyCode {
            case 53: session.stop()
            case 15: session.restart()
            case 126: session.faster()
            case 125: session.slower()
            case 124: session.nextCue()
            case 123: session.previousCue()
            case 49: session.pauseOrResume()
            default: return false
            }
            return true
        }
        if !handled {
            super.keyDown(with: event)
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown,
           let container = contentView as? PrompterContainer,
           !container.strip.isHidden,
           container.strip.alphaValue > 0.2 {
            let local = container.strip.convert(event.locationInWindow, from: nil)
            if container.strip.bounds.contains(local) {
                container.strip.press(at: local)
                return
            }
        }
        if event.type == .scrollWheel {
            let delta = event.scrollingDeltaY
            let precise = event.hasPreciseScrollingDeltas
            let inverted = event.isDirectionInvertedFromDevice
            let phase = event.phase.rawValue
            let momentum = event.momentumPhase.rawValue
            MainActor.assumeIsolated {
                PrompterController.instance?.handleScroll(
                    delta: delta,
                    precise: precise,
                    inverted: inverted,
                    phaseRaw: phase,
                    momentumRaw: momentum
                )
            }
            return
        }
        super.sendEvent(event)
    }
}

final class PrompterHost: NSHostingView<PrompterScreen> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
    }
}

final class FirstMouseCell: NSButtonCell {
    override func accessibilityPerformPress() -> Bool {
        (controlView as? FirstMouseButton)?.send()
        return true
    }
}

final class FirstMouseButton: NSButton {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        cell = FirstMouseCell()
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A non-activating panel never becomes key, so the normal click waits for a
    /// mouse-up that is not delivered. Fire on the first mouse-down.
    override func mouseDown(with event: NSEvent) {
        isHighlighted = true
        send()
        isHighlighted = false
    }

    override func accessibilityPerformPress() -> Bool {
        send()
        return true
    }

    func send() {
        guard let action else { return }
        NSApp.sendAction(action, to: target, from: self)
    }
}

final class HoverStrip: NSVisualEffectView {
    let stopButton = FirstMouseButton()
    let pauseButton = FirstMouseButton()
    let restartButton = FirstMouseButton()
    let quickButton = FirstMouseButton()
    let dockButton = FirstMouseButton()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        material = .hudWindow
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.borderWidth = 0.6
        layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        isHidden = true
        alphaValue = 0
        setAccessibilityIdentifier("eyeline.hoverBar")
        _ = make("pause.fill", "Pause", "eyeline.pause", #selector(pause(_:)))
        _ = make("arrow.counterclockwise", "Restart", "eyeline.restart", #selector(restart(_:)))
        _ = make("slider.horizontal.3", "Quick Settings", "eyeline.quick", #selector(quick(_:)))
        _ = make("rectangle.topthird.inset.filled", "Dock under camera", "eyeline.dock", #selector(dock(_:)))
        _ = make("xmark", "Stop", "eyeline.stop", #selector(stopPrompter(_:)))
        let stack = NSStackView(views: [pauseButton, restartButton, quickButton, dockButton, stopButton])
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0.2 else { return nil }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        press(at: convert(event.locationInWindow, from: nil))
    }

    func press(at point: NSPoint) {
        let buttons = [pauseButton, restartButton, quickButton, dockButton, stopButton]
        guard !buttons.isEmpty else { return }
        let slot = bounds.width / CGFloat(buttons.count)
        let index = min(buttons.count - 1, max(0, Int(point.x / max(slot, 1))))
        buttons[index].send()
    }

    func setPaused(_ paused: Bool) {
        let name = paused ? "play.fill" : "pause.fill"
        pauseButton.image = NSImage(systemSymbolName: name, accessibilityDescription: paused ? "Play" : "Pause")
        pauseButton.setAccessibilityLabel(paused ? "Play" : "Pause")
    }

    private func make(_ symbol: String, _ label: String, _ identifier: String, _ action: Selector) -> NSButton {
        let button: FirstMouseButton
        switch identifier {
        case "eyeline.pause": button = pauseButton
        case "eyeline.restart": button = restartButton
        case "eyeline.quick": button = quickButton
        case "eyeline.dock": button = dockButton
        default: button = stopButton
        }
        button.bezelStyle = .recessed
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.imageScaling = .scaleProportionallyDown
        button.target = self
        button.action = action
        button.setAccessibilityIdentifier(identifier)
        button.setAccessibilityLabel(label)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        button.heightAnchor.constraint(equalToConstant: 24).isActive = true
        return button
    }

    @objc private func stopPrompter(_ sender: Any?) {
        try? "stopped".write(toFile: "/tmp/eyeline-stopped", atomically: true, encoding: .utf8)
        MainActor.assumeIsolated { AppModel.shared.session.stop() }
    }

    @objc private func pause(_ sender: Any?) {
        MainActor.assumeIsolated { AppModel.shared.session.pauseOrResume() }
    }

    @objc private func restart(_ sender: Any?) {
        MainActor.assumeIsolated { AppModel.shared.session.restart() }
    }

    @objc private func dock(_ sender: Any?) {
        MainActor.assumeIsolated { AppModel.shared.settings.floating = false }
    }

    @objc private func quick(_ sender: Any?) {
        MainActor.assumeIsolated {
            let session = AppModel.shared.session
            session.quickSettingsOpen.toggle()
            session.chromeHot = true
        }
    }
}

final class PrompterContainer: NSView {
    let hosting: PrompterHost
    let strip = HoverStrip(frame: .zero)
    var resizeDrag: ResizeDrag?
    private var tracking: NSTrackingArea?

    init(hosting: PrompterHost) {
        self.hosting = hosting
        super.init(frame: hosting.bounds)
        addSubview(hosting)
        addSubview(strip)
    }

    private var stripShown = false

    func setStrip(visible: Bool, paused: Bool) {
        strip.setPaused(paused)
        guard visible != stripShown else { return }
        stripShown = visible
        if visible {
            strip.isHidden = false
            strip.alphaValue = 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                self.strip.animator().alphaValue = 1
            }
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.3
                self.strip.animator().alphaValue = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
                guard let self, !self.stripShown else { return }
                self.strip.isHidden = true
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        hosting.frame = bounds
        let width = min(bounds.width - 24, 280)
        strip.frame = NSRect(x: (bounds.width - width) / 2, y: 12, width: max(width, 40), height: 36)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }
        if !strip.isHidden, strip.alphaValue > 0.2, strip.frame.contains(local) {
            let hit = strip.hitTest(strip.convert(local, from: self))
            if hit != nil { return hit }
        }
        if !edges(at: local).isEmpty {
            return self
        }
        return hosting.hitTest(hosting.convert(point, from: superview))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        updateHover(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        MainActor.assumeIsolated {
            let session = AppModel.shared.session
            if !TourDriver.shared.lockHover {
                session.chromeHot = false
            }
            NSCursor.arrow.set()
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        updateHover(at: point)
        let edges = edges(at: point)
        cursor(for: edges).set()
    }

    private func updateHover(at point: NSPoint) {
        MainActor.assumeIsolated {
            let session = AppModel.shared.session
            guard session.phase == .live, !TourDriver.shared.lockHover else { return }
            let strip = point.y - bounds.minY
            let reach: CGFloat = session.quickSettingsOpen ? bounds.height * 0.62 : 56
            session.chromeHot = bounds.contains(point) && strip >= 0 && strip <= reach
        }
    }

    override func mouseDown(with event: NSEvent) {
        let edges = edges(at: convert(event.locationInWindow, from: nil))
        guard !edges.isEmpty, let window else {
            super.mouseDown(with: event)
            return
        }
        let origin = NSEvent.mouseLocation
        let start = MainActor.assumeIsolated { PrompterController.instance?.logicalFrame ?? .zero }
        let panelStart = start == .zero ? window.frame : start
        MainActor.assumeIsolated {
            PrompterController.instance?.beginResize(edges: edges, start: panelStart, mouse: origin)
        }
        window.trackEvents(
            matching: [.leftMouseDragged, .leftMouseUp],
            timeout: NSEvent.foreverDuration,
            mode: .eventTracking
        ) { event, stop in
            guard let event else { return }
            if event.type == .leftMouseUp {
                stop.pointee = true
                MainActor.assumeIsolated {
                    PrompterController.instance?.endResize()
                }
                return
            }
            let mouse = NSEvent.mouseLocation
            MainActor.assumeIsolated {
                PrompterController.instance?.dragResize(to: mouse)
            }
        }
    }

    private func edges(at point: NSPoint) -> ResizeEdges {
        let live = MainActor.assumeIsolated {
            AppModel.shared.session.phase == .live && !AppModel.shared.session.collapsed
        }
        guard live else { return [] }
        let floating = MainActor.assumeIsolated { AppModel.shared.settings.floating }
        let margin: CGFloat = 14
        var result: ResizeEdges = []
        if abs(point.x - bounds.minX) <= margin { result.insert(.left) }
        if abs(point.x - bounds.maxX) <= margin { result.insert(.right) }
        if abs(point.y - bounds.minY) <= margin { result.insert(.bottom) }
        if floating && abs(point.y - bounds.maxY) <= margin { result.insert(.top) }
        return result
    }

    private func cursor(for edges: ResizeEdges) -> NSCursor {
        if edges.affectsWidth && edges.affectsHeight { return .crosshair }
        if edges.affectsWidth { return .resizeLeftRight }
        if edges.affectsHeight { return .resizeUpDown }
        let live = MainActor.assumeIsolated {
            AppModel.shared.session.phase == .live && !AppModel.shared.session.collapsed
        }
        return live ? .openHand : .arrow
    }
}

final class FramePump: NSObject {
    nonisolated(unsafe) private var link: CADisplayLink?

    deinit {
        link?.invalidate()
    }

    @MainActor
    func start() {
        guard link == nil else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let displayLink = screen.displayLink(target: self, selector: #selector(step(_:)))
        displayLink.add(to: .main, forMode: .common)
        link = displayLink
    }

    @MainActor
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc nonisolated private func step(_ link: CADisplayLink) {
        let dt = min(max(link.targetTimestamp - link.timestamp, 0), 0.05)
        MainActor.assumeIsolated {
            PrompterController.instance?.tick(dt)
        }
    }
}
