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
    private var chromeKey = ""
    private var appliedMicrophone = ""
    fileprivate var logicalFrame: CGRect = .zero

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
    }

    /// NotificationCenter invokes this on the main queue. Keep it nonisolated so the call itself is not a main-actor hop.
    private nonisolated static func screenParametersChanged(_: Notification) {
        MainActor.assumeIsolated {
            PrompterController.instance?.syncTargets()
        }
    }

    func presentationBegan() {
        closing = false
        guard let screen = chooseScreen() else { return }
        anchor = ScreenAnchor(screen: screen)
        ensureWindow()
        guard let panel, let anchor else { return }
        let pill = pillFrame(on: anchor)
        remember(pill)
        panel.setFrame(SpeakingGlowLayout.containerFrame(around: pill), display: false)
        panel.alphaValue = 1
        snap(to: pill, top: pill.height / 2, bottom: pill.height / 2)
        updateChrome(force: true)
        panel.orderFrontRegardless()
        syncTargets()
        pump.start()
        NSApp.windows.first { $0.identifier?.rawValue == "eyeline.editor" }?.orderOut(nil)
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
        guard session.isPresenting || closing, let anchor else { return }
        let frame: CGRect
        let top: CGFloat
        let bottom: CGFloat
        let floating = settings.floating && session.phase == .live
        if closing {
            frame = pillFrame(on: anchor)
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
        let inset = floating ? 28.0 : Double(max(anchor.menuBarHeight, 20) + 16)
        if abs(session.readingInset - inset) > 0.5 {
            session.readingInset = inset
        }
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
        guard !resizing else { return }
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
        panel?.setFrame(SpeakingGlowLayout.containerFrame(around: frame), display: true)
        panel?.invalidateShadow()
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
        }
        if !resizing {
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
        let windowFrame = SpeakingGlowLayout.containerFrame(around: frame)
        remember(frame)
        if force || panel.frame.integral != windowFrame {
            panel.setFrame(windowFrame, display: true)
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
        created.acceptsMouseMovedEvents = true
        created.titleVisibility = .hidden
        created.titlebarAppearsTransparent = true
        created.isExcludedFromWindowsMenu = true
        created.identifier = NSUserInterfaceItemIdentifier("eyeline.prompter")
        created.delegate = self

        let hosting = NSHostingView(rootView: PrompterScreen())
        hosting.sizingOptions = []
        hosting.appearance = NSAppearance(named: .darkAqua)
        let root = PrompterContainer(hosting: hosting)
        created.contentView = root
        panel = created
        container = root
    }

    private func updateChrome(force: Bool) {
        guard let panel else { return }
        let floating = settings.floating && session.phase == .live && !closing
        let key = "\(floating)"
        if !force && key == chromeKey { return }
        chromeKey = key
        var mask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        if floating { mask.insert(.resizable) }
        panel.styleMask = mask
        panel.isMovableByWindowBackground = floating
        panel.isMovable = floating
        panel.hasShadow = false
        CaptureVisibility.apply(to: panel)
        panel.invalidateShadow()
    }

    private func chooseScreen() -> NSScreen? {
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
        let screen = anchor.screen.frame
        let minWidth = floating ? 320.0 : max(320, (anchor.notchWidth ?? 180) + 36)
        let maxWidth = screen.width - (floating ? 32 : 16)
        let maxHeight = floating ? anchor.screen.visibleFrame.height - 24 : screen.height * 0.82
        let width = min(max(frame.width, minWidth), max(maxWidth, minWidth))
        let height = min(max(frame.height, 160), max(maxHeight, 160))
        if floating {
            var origin = frame.origin
            let limit = anchor.screen.visibleFrame.insetBy(dx: 8, dy: 8)
            if origin.x < limit.minX { origin.x = limit.minX }
            if origin.y < limit.minY { origin.y = limit.minY }
            if origin.x + width > limit.maxX { origin.x = max(limit.minX, limit.maxX - width) }
            if origin.y + height > limit.maxY { origin.y = max(limit.minY, limit.maxY - height) }
            return CGRect(x: origin.x, y: origin.y, width: width, height: height).integral
        }
        return CGRect(
            x: screen.midX - width / 2,
            y: screen.maxY - height,
            width: width,
            height: height
        ).integral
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
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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

    override func sendEvent(_ event: NSEvent) {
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

final class PrompterContainer: NSView {
    let hosting: NSHostingView<PrompterScreen>
    var resizeDrag: ResizeDrag?
    private var tracking: NSTrackingArea?

    init(hosting: NSHostingView<PrompterScreen>) {
        self.hosting = hosting
        super.init(frame: hosting.bounds)
        addSubview(hosting)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        hosting.frame = bounds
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
        let livePanel = panelRect().insetBy(dx: -14, dy: -14)
        guard livePanel.contains(local) else { return nil }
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
            AppModel.shared.session.setHovering(false)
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
        let inside = panelRect().contains(point)
        MainActor.assumeIsolated {
            guard AppModel.shared.session.phase == .live else { return }
            AppModel.shared.session.setHovering(inside)
        }
    }

    private func panelRect() -> CGRect {
        let size = MainActor.assumeIsolated {
            CGSize(width: AppModel.shared.session.panelWidth, height: AppModel.shared.session.panelHeight)
        }
        guard size.width > 1, size.height > 1 else { return bounds }
        let bleedX = max(0, (bounds.width - size.width) / 2)
        let bleedY = max(0, bounds.height - size.height)
        return CGRect(x: bleedX, y: bleedY, width: size.width, height: size.height)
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
        let live = MainActor.assumeIsolated { AppModel.shared.session.phase == .live }
        guard live else { return [] }
        let floating = MainActor.assumeIsolated { AppModel.shared.settings.floating }
        let margin: CGFloat = 9
        let panel = panelRect()
        var result: ResizeEdges = []
        if abs(point.x - panel.minX) <= margin { result.insert(.left) }
        if abs(point.x - panel.maxX) <= margin { result.insert(.right) }
        if abs(point.y - panel.minY) <= margin { result.insert(.bottom) }
        if floating && abs(point.y - panel.maxY) <= margin { result.insert(.top) }
        return result
    }

    private func cursor(for edges: ResizeEdges) -> NSCursor {
        if edges.affectsWidth && edges.affectsHeight { return .crosshair }
        if edges.affectsWidth { return .resizeLeftRight }
        if edges.affectsHeight { return .resizeUpDown }
        return .arrow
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
