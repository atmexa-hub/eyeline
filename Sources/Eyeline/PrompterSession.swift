import AppKit
import EyelineCore
import Foundation
import Observation
#if canImport(Darwin)
import Darwin
#endif

struct SilenceHint: Equatable {
    var message: String
    var offerSettings: Bool
    var offerPrivacy: Bool
}

@MainActor
@Observable
final class PrompterSession {
    enum Phase: Equatable {
        case idle
        case countdown(Int)
        case live
        case collapsed
    }

    var phase: Phase = .idle
    var hovering = false
    var latchedPause = false
    var voiceLevel: Double = 0
    /// Speaking aura. Snaps up with the voice and decays quickly back to silence.
    var glowLevel: Double = 0
    var paintGeneration: Int = 0
    var panelWidth: Double = 0
    var panelHeight: Double = 0
    var voiceGateOpen = false
    var silenceHint: SilenceHint?
    var scroll = ScrollModel()
    var topRadius: Double = 18
    var bottomRadius: Double = 32
    var readingInset: Double = 40
    var viewportHeight: Double = 300
    var contentWidth: Double = 600
    var linePositions: [Int: Double] = [:]
    var currentCueID: Int?
    var layoutGeneration = 0
    /// Settings preview. The panel is on screen, but Start still begins a real session.
    var isPreview = false
    var keepsEditorVisible = false

    private var gate = VoiceGate()
    private var noise = NoiseFloor()
    private var smoothedLevel: Double = 0
    private var generation = 0
    private var silenceClock: Double = 0
    private var heardSpeech = false
    private var voiceDenied = false
    private var manualHold: Double = 0
    private var cachedKey = ""
    private var cachedParse = ParsedScript(lines: [], cues: [])
    private var pendingCueID: Int?
    private var runStarted: Date?
    private var movingTime: Double = 0
    private var paceSum: Double = 0
    private var peakProgress: Double = 0

    var isPresenting: Bool { phase != .idle }
    /// A real read, not the settings preview.
    var isRunning: Bool { isPresenting && !isPreview }

    var countdownValue: Int? {
        if case .countdown(let value) = phase { return value }
        return nil
    }

    func currentParse() -> ParsedScript {
        let script = AppModel.shared.scripts.selected
        let key = "\(script?.id.uuidString ?? "")\u{0}\(script?.body ?? "")"
        if key != cachedKey {
            cachedKey = key
            cachedParse = ScriptMarkup.parse(script?.body ?? "")
            layoutGeneration &+= 1
        }
        return cachedParse
    }

    func toggle() {
        if isPreview {
            promotePreview()
        } else if phase == .idle {
            start()
        } else {
            stop()
        }
    }

    func start() {
        if isPreview {
            promotePreview()
            return
        }
        guard phase == .idle else { return }
        let store = AppModel.shared.scripts
        if store.selected == nil {
            if store.scripts.isEmpty {
                store.newScript()
            } else {
                store.selectedID = store.scripts.first?.id
            }
        }
        generation += 1
        let token = generation
        scroll.reset()
        latchedPause = false
        hovering = false
        heardSpeech = false
        silenceClock = 0
        silenceHint = nil
        voiceDenied = false
        voiceGateOpen = false
        gate = VoiceGate()
        smoothedLevel = 0
        voiceLevel = 0
        pendingCueID = nil
        currentCueID = currentParse().cues.first?.id
        isPreview = false
        keepsEditorVisible = false
        beginRunTracking()
        let settings = AppModel.shared.settings
        let countdown = settings.countdownEnabled && settings.countdownSeconds > 0
        phase = countdown ? .countdown(settings.countdownSeconds) : .live
        PrompterController.instance?.presentationBegan()
        if countdown {
            Task { await countDown(token: token) }
        } else {
            beginLive()
        }
    }

    func stop(restoreEditor: Bool = true) {
        guard phase != .idle else {
            if restoreEditor { AppModel.shared.showEditor() }
            return
        }
        finishRunTracking()
        generation += 1
        phase = .idle
        isPreview = false
        keepsEditorVisible = false
        latchedPause = false
        hovering = false
        silenceHint = nil
        voiceGateOpen = false
        glowLevel = 0
        VoiceMonitor.shared.stop()
        PrompterController.instance?.presentationEnded()
        if restoreEditor {
            AppModel.shared.showEditor()
        }
    }

    func collapse() {
        guard phase == .live else { return }
        if isPreview {
            endSettingsPreview()
            return
        }
        hovering = false
        latchedPause = true
        scroll.velocity = 0
        phase = .collapsed
        PrompterController.instance?.syncTargets()
    }

    func expand() {
        guard phase == .collapsed else { return }
        phase = .live
        PrompterController.instance?.syncTargets()
    }

    func beginSettingsPreview() {
        guard !TourDriver.shared.active else { return }
        guard phase == .idle else { return }
        generation += 1
        isPreview = true
        keepsEditorVisible = true
        scroll.reset()
        latchedPause = true
        hovering = false
        silenceHint = nil
        voiceGateOpen = false
        glowLevel = 0.55
        voiceLevel = 0.55
        currentCueID = currentParse().cues.first?.id
        phase = .live
        PrompterController.instance?.presentationBegan()
    }

    func endSettingsPreview() {
        guard isPreview else { return }
        stop(restoreEditor: false)
    }

    private func promotePreview() {
        isPreview = false
        keepsEditorVisible = false
        latchedPause = false
        glowLevel = 0
        generation += 1
        let token = generation
        beginRunTracking()
        let settings = AppModel.shared.settings
        let countdown = settings.countdownEnabled && settings.countdownSeconds > 0
        if countdown {
            phase = .countdown(settings.countdownSeconds)
            PrompterController.instance?.syncTargets()
            NSApp.windows.first { $0.identifier?.rawValue == "eyeline.editor" }?.orderOut(nil)
            Task { await countDown(token: token) }
        } else {
            NSApp.windows.first { $0.identifier?.rawValue == "eyeline.editor" }?.orderOut(nil)
            beginLive()
        }
    }

    private func beginRunTracking() {
        runStarted = Date()
        movingTime = 0
        paceSum = 0
        peakProgress = 0
    }

    private func finishRunTracking() {
        defer { runStarted = nil }
        guard let started = runStarted, !isPreview, !TourDriver.shared.active else { return }
        let duration = Date().timeIntervalSince(started)
        guard duration >= 1, let script = AppModel.shared.scripts.selected else { return }
        let progress = max(peakProgress, sessionProgress(offset: scroll.offset, maxOffset: scroll.maxOffset))
        let pace = movingTime > 0.25 ? paceSum / movingTime : 0
        let settings = AppModel.shared.settings
        let column = PanelChrome.column(panelWidth: max(panelWidth, settings.width), margin: settings.margin).width
        let wpm = pace > 0
            ? ReadingEstimate.wordsPerMinute(
                pointsPerSecond: pace,
                fontSize: settings.textSize,
                lineSpacing: settings.lineSpacing,
                columnWidth: column
            )
            : 0
        let cueTitle = currentParse().cues.first { $0.id == currentCueID }?.title ?? ""
        AppModel.shared.scripts.recordSession(
            PromptSessionLog(
                id: UUID(),
                scriptID: script.id,
                scriptTitle: script.title,
                cueTitle: cueTitle,
                startedAt: started,
                duration: duration,
                progress: progress,
                averagePace: pace,
                wordsPerMinute: wpm
            )
        )
    }

    func pauseOrResume() {
        switch phase {
        case .idle:
            start()
        case .countdown:
            generation += 1
            beginLive()
        case .live:
            latchedPause.toggle()
            if latchedPause {
                scroll.velocity = 0
            }
        case .collapsed:
            expand()
        }
    }

    func faster() {
        AppModel.shared.settings.speed = SpeedSteps.next(after: AppModel.shared.settings.speed)
    }

    func slower() {
        AppModel.shared.settings.speed = SpeedSteps.previous(before: AppModel.shared.settings.speed)
    }

    func nextCue() {
        moveCue(by: 1)
    }

    func previousCue() {
        moveCue(by: -1)
    }

    /// Tour-only. Shows the countdown panel and does not start the countdown timer or the microphone.
    func beginTourCountdown() {
        generation += 1
        scroll.reset()
        latchedPause = false
        hovering = false
        silenceHint = nil
        voiceDenied = false
        voiceGateOpen = false
        voiceLevel = 0
        smoothedLevel = 0
        phase = .countdown(3)
        PrompterController.shared.presentationBegan()
    }

    /// Tour-only. Opens the live panel without requesting microphone permission.
    func beginTourLive(paused: Bool) {
        generation += 1
        hovering = false
        silenceHint = nil
        voiceDenied = false
        voiceGateOpen = false
        latchedPause = paused
        if paused { scroll.velocity = 0 }
        phase = .live
        PrompterController.shared.syncTargets()
    }

    func setTourPaused(_ paused: Bool) {
        latchedPause = paused
        if paused { scroll.velocity = 0 }
    }

    func setHovering(_ value: Bool) {
        if !value, TourDriver.shared.lockHover { return }
        hovering = value
        if value {
            scroll.velocity = 0
        }
    }

    func noteWheel(delta: Double, ended: Bool) {
        guard phase == .live else { return }
        scroll.drag(by: delta)
        if ended {
            scroll.endDrag()
            manualHold = 0.40
        } else {
            manualHold = 0.45
        }
    }

    func focusCue(_ cue: Cue) {
        AppModel.shared.scripts.reveal(utf16: cue.utf16Offset)
        currentCueID = cue.id
        guard phase == .live else { return }
        if let y = linePositions[cue.id] {
            scroll.jump(to: max(0, y - readingInset))
            pendingCueID = nil
        } else {
            pendingCueID = cue.id
        }
    }

    func updatePositions(_ positions: [Int: Double]) {
        guard positions != linePositions else { return }
        linePositions = positions
    }

    func tick(dt: Double) {
        paintGeneration &+= 1
        let settings = AppModel.shared.settings
        let raw: Double
        let previewing = isPreview || (TourDriver.shared.active && TourDriver.shared.previewLevel != nil)
        if TourDriver.shared.active, let preview = TourDriver.shared.previewLevel {
            raw = preview
        } else if isPreview {
            raw = 0.55 * settings.glowIntensity
        } else if VoiceMonitor.shared.running {
            raw = normalizedVoiceLevel(rms: VoiceMonitor.shared.currentRMS(), gainBoost: settings.gainBoost)
        } else {
            raw = 0
        }
        let heard = noise.process(level: raw, enabled: settings.noiseSuppression && !previewing)
        let tau = heard > smoothedLevel ? 0.03 : 0.14
        let blend = dt <= 0 ? 1 : (1 - exp(-dt / tau))
        smoothedLevel += (heard - smoothedLevel) * blend
        voiceLevel = min(max(smoothedLevel, 0), 1)
        if heard >= glowLevel {
            glowLevel = heard
        } else {
            let decay = 1 - exp(-dt / 0.11)
            glowLevel += (raw - glowLevel) * decay
            if glowLevel < 0.012 { glowLevel = 0 }
        }

        let driving = settings.scrollMode == .voice && settings.voiceEnabled && VoiceMonitor.shared.running && !voiceDenied && !isPreview
        if driving {
            let threshold = voiceThreshold(sensitivity: settings.sensitivity)
            voiceGateOpen = gate.update(level: voiceLevel, threshold: threshold, dt: dt)
            if voiceGateOpen {
                heardSpeech = true
                silenceClock = 0
                if silenceHint?.offerPrivacy == false {
                    silenceHint = nil
                }
            } else if phase == .live, !heardSpeech, silenceHint == nil {
                silenceClock += max(dt, 0)
                if silenceClock > 6 {
                    silenceHint = SilenceHint(
                        message: "No audio from \(VoiceMonitor.shared.displayName).",
                        offerSettings: true,
                        offerPrivacy: false
                    )
                }
            }
        } else {
            voiceGateOpen = false
        }

        if hovering || latchedPause {
            scroll.velocity = 0
        }
        if manualHold > 0 {
            manualHold = max(0, manualHold - dt)
        }

        let speed = desiredSpeed(settings: settings)
        if speed > 0, runStarted != nil, !isPreview {
            movingTime += dt
            paceSum += speed
            peakProgress = max(peakProgress, sessionProgress(offset: scroll.offset, maxOffset: scroll.maxOffset))
        }
        scroll.viewportHeight = viewportHeight
        scroll.tick(dt: dt, desiredSpeed: speed, settleOverscroll: !scroll.dragging)
        if settings.loopScript, scroll.atEnd, speed > 0, !scroll.dragging, scroll.cueTarget == nil {
            scroll.offset = 0
        }
        resolvePendingCue()
        updateCurrentCue()
    }

    private func beginLive() {
        phase = .live
        PrompterController.instance?.syncTargets()
        let settings = AppModel.shared.settings
        guard settings.scrollMode == .voice, settings.voiceEnabled else { return }
        Task { await armVoice() }
    }

    private func armVoice() async {
        let allowed = await VoiceMonitor.shared.prepare()
        guard phase == .live else {
            VoiceMonitor.shared.stop()
            return
        }
        if !allowed {
            voiceDenied = true
            silenceHint = SilenceHint(
                message: "Microphone access is off, so the script scrolls on a timer.",
                offerSettings: false,
                offerPrivacy: true
            )
            return
        }
        do {
            try VoiceMonitor.shared.start()
            if let note = VoiceMonitor.shared.lastError {
                silenceHint = SilenceHint(message: note, offerSettings: true, offerPrivacy: false)
            }
        } catch {
            voiceDenied = true
            silenceHint = SilenceHint(
                message: "The microphone didn’t start. The script scrolls on a timer.",
                offerSettings: true,
                offerPrivacy: false
            )
        }
    }

    private func countDown(token: Int) async {
        let seconds = max(AppModel.shared.settings.countdownSeconds, 1)
        for value in stride(from: seconds, through: 1, by: -1) {
            if generation != token || phase == .idle { return }
            phase = .countdown(value)
            PrompterController.instance?.syncTargets()
            try? await Task.sleep(nanoseconds: 700_000_000)
        }
        if generation != token || phase == .idle { return }
        beginLive()
    }

    private func desiredSpeed(settings: PrompterSettings) -> Double {
        guard phase == .live else { return 0 }
        if hovering || latchedPause || scroll.dragging || manualHold > 0 || isPreview { return 0 }
        switch settings.scrollMode {
        case .manual:
            return 0
        case .continuous:
            return adaptiveSpeed(base: settings.speed, level: voiceLevel, enabled: settings.adaptiveTempo)
        case .voice:
            if settings.voiceEnabled && !voiceDenied {
                if VoiceMonitor.shared.running {
                    return voiceGateOpen
                        ? adaptiveSpeed(base: settings.speed, level: voiceLevel, enabled: settings.adaptiveTempo)
                        : 0
                }
                // Keep still while the microphone starts. After it fails, fall through to a timer.
                if silenceHint == nil { return 0 }
            }
            return adaptiveSpeed(base: settings.speed, level: voiceLevel, enabled: settings.adaptiveTempo)
        }
    }

    private func moveCue(by delta: Int) {
        let cues = currentParse().cues
        guard !cues.isEmpty else { return }
        let currentIndex = cues.firstIndex(where: { $0.id == currentCueID }) ?? (delta > 0 ? -1 : 0)
        let nextIndex = min(max(currentIndex + delta, 0), cues.count - 1)
        focusCue(cues[nextIndex])
    }

    private func resolvePendingCue() {
        guard let pendingCueID, let y = linePositions[pendingCueID] else { return }
        scroll.jump(to: max(0, y - readingInset))
        currentCueID = pendingCueID
        self.pendingCueID = nil
    }

    private func updateCurrentCue() {
        guard pendingCueID == nil else { return }
        let marker = scroll.displayOffset + readingInset + 6
        var current: Int?
        for cue in currentParse().cues {
            guard let y = linePositions[cue.id] else { continue }
            if y <= marker {
                current = cue.id
            }
        }
        currentCueID = current ?? currentParse().cues.first?.id
    }
}
