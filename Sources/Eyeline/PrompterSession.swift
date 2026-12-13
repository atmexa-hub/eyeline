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
    var renderFontSize: Double = 32
    var renderLineHeight: Double = 42
    var renderMargin: Double = 28
    var renderContentWidth: Double = 600
    var rowMetrics: [RowMetric] = []
    var collapsed = false
    var ownedPreview = false
    /// Mouse is in the bottom strip, so the discreet control bar may show.
    var chromeHot = false
    var quickSettingsOpen = false
    /// The floating panel is over the camera and will dock if released.
    var dockMagnet = false
    var linePositions: [Int: Double] = [:]
    var currentCueID: Int?
    var layoutGeneration = 0

    private var gate = VoiceGate()
    private var smoothedLevel: Double = 0
    private var generation = 0
    private var silenceClock: Double = 0
    private var heardSpeech = false
    private var voiceDenied = false
    private var manualHold: Double = 0
    private var cachedKey = ""
    private var cachedParse = ParsedScript(lines: [], cues: [])
    private var pendingCueID: Int?
    private var previewToken = 0
    private var recordingSession = false
    private var sessionStartedAt: Date?
    private var noiseFloor = NoiseFloor()
    private var pinOpeningLine = false

    private static let resumeKey = "eyeline.resumeOffsets"

    var isPresenting: Bool { phase != .idle }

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
        if phase == .idle {
            start()
        } else {
            stop()
        }
    }

    func start(resume: Bool = false) {
        let upgrading = ownedPreview && phase != .idle
        guard phase == .idle || upgrading else { return }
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
        ownedPreview = false
        previewToken += 1
        collapsed = false
        scroll.reset()
        rowMetrics = []
        pinOpeningLine = true
        if resume, let saved = storedOffset() {
            scroll.offset = saved
            pinOpeningLine = false
        }
        latchedPause = false
        hovering = false
        heardSpeech = false
        silenceClock = 0
        silenceHint = nil
        voiceDenied = false
        voiceGateOpen = false
        gate = VoiceGate()
        noiseFloor = NoiseFloor()
        smoothedLevel = 0
        voiceLevel = 0
        glowLevel = 0
        pendingCueID = nil
        currentCueID = currentParse().cues.first?.id
        store.snapshotSelected()
        recordingSession = true
        sessionStartedAt = Date()
        let seconds = AppModel.shared.settings.countdownSeconds
        phase = seconds > 0 ? .countdown(seconds) : .live
        if upgrading {
            PrompterController.instance?.syncTargets()
        } else {
            PrompterController.instance?.presentationBegan()
        }
        if seconds > 0 {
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
        parkProgress()
        recordSessionIfNeeded()
        generation += 1
        phase = .idle
        latchedPause = false
        hovering = false
        collapsed = false
        ownedPreview = false
        previewToken += 1
        silenceHint = nil
        voiceGateOpen = false
        glowLevel = 0
        VoiceMonitor.shared.stop()
        PrompterController.instance?.presentationEnded()
        if restoreEditor {
            AppModel.shared.showEditor()
        }
    }

    func restart() {
        guard phase == .live || countdownValue != nil else { return }
        scroll.reset()
        rowMetrics = []
        pinOpeningLine = true
        latchedPause = false
    }

    /// Keeps offset at the top until countdown is over and the panel has its final height.
    /// Measured row positions are not used: they are often still the countdown window, or screen coordinates.
    func holdOpeningLine(panelHeight: Double, targetHeight: Double) {
        guard pinOpeningLine else { return }
        scroll.offset = 0
        scroll.overscroll = 0
        scroll.velocity = 0
        scroll.cueTarget = nil
        let settled = phase == .live && panelHeight > 100 && abs(panelHeight - targetHeight) < 14
        if settled {
            pinOpeningLine = false
        }
    }

    private func noteOpening() {
        guard ProcessInfo.processInfo.environment["EYELINE_UITEST"] == "1" else { return }
        let first = rowMetrics.first { !$0.text.isEmpty }
        let line = [
            "offset \(scroll.offset)",
            "display \(scroll.displayOffset)",
            "vel \(scroll.velocity)",
            "cue \(scroll.cueTarget ?? -1)",
            "pin \(pinOpeningLine)",
            "panel \(panelHeight)",
            "target \(AppModel.shared.settings.height)",
            "viewport \(viewportHeight)",
            "inset \(readingInset)",
            "content \(scroll.contentHeight)",
            "mode \(AppModel.shared.settings.scrollMode)",
            "rows \(rowMetrics.count)",
            "firstTop \(first?.top ?? -1)",
            "first \(first?.text ?? "")",
        ].joined(separator: " ")
        try? line.write(toFile: "/tmp/eyeline-marker.txt", atomically: true, encoding: .utf8)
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

    func collapse() {
        guard phase == .live else { return }
        collapsed = true
        latchedPause = true
        scroll.velocity = 0
        PrompterController.instance?.syncTargets()
    }

    func expand() {
        guard collapsed else { return }
        collapsed = false
        PrompterController.instance?.syncTargets()
    }

    /// Shows the real panel while Prompter or Appearance settings move, without starting a take.
    func previewAppearance() {
        if TourDriver.shared.active { return }
        if phase == .idle {
            ownedPreview = true
            collapsed = false
            latchedPause = true
            recordingSession = false
            glowLevel = 0.55
            voiceLevel = 0.55
            phase = .live
            PrompterController.instance?.presentationBegan(hidingEditor: false)
        } else if ownedPreview {
            glowLevel = 0.55
            layoutGeneration &+= 1
            PrompterController.instance?.syncTargets()
        } else if phase == .live {
            layoutGeneration &+= 1
            PrompterController.instance?.syncTargets()
        }
        guard ownedPreview else { return }
        previewToken += 1
        let token = previewToken
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard token == self.previewToken, self.ownedPreview, self.phase == .live else { return }
            self.ownedPreview = false
            self.stop(restoreEditor: false)
        }
    }

    func setHovering(_ value: Bool) {
        if !value, TourDriver.shared.lockHover { return }
        hovering = value
        chromeHot = value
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
        if TourDriver.shared.active, let preview = TourDriver.shared.previewLevel {
            raw = preview
        } else if ownedPreview {
            raw = 0.55
        } else if VoiceMonitor.shared.running {
            raw = normalizedVoiceLevel(rms: VoiceMonitor.shared.currentRMS(), gainBoost: settings.gainBoost)
        } else {
            raw = 0
        }
        let heard = noiseFloor.cleaned(level: raw, dt: dt, enabled: settings.noiseSuppression && !ownedPreview)
        if ownedPreview || (TourDriver.shared.active && TourDriver.shared.previewLevel != nil) {
            smoothedLevel = raw
            voiceLevel = raw
            glowLevel = raw
        } else {
            let tau = heard > smoothedLevel ? 0.03 : 0.14
            let blend = dt <= 0 ? 1 : (1 - exp(-dt / tau))
            smoothedLevel += (heard - smoothedLevel) * blend
            voiceLevel = min(max(smoothedLevel, 0), 1)
            if heard >= glowLevel {
                glowLevel = heard
            } else {
                let decay = 1 - exp(-dt / 0.11)
                glowLevel += (heard - glowLevel) * decay
                if glowLevel < 0.012 { glowLevel = 0 }
            }
        }

        let driving = settings.voiceEnabled && VoiceMonitor.shared.running && !voiceDenied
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

        if latchedPause || collapsed || ownedPreview {
            scroll.velocity = 0
        }
        if manualHold > 0 {
            manualHold = max(0, manualHold - dt)
        }

        let speed = desiredSpeed(settings: settings)
        let advance = TextLayout.mayAdvance(isLive: phase == .live, holdingOpeningLine: pinOpeningLine) ? speed : 0
        if !TextLayout.mayAdvance(isLive: phase == .live, holdingOpeningLine: pinOpeningLine) {
            scroll.velocity = 0
        }
        scroll.viewportHeight = viewportHeight
        scroll.tick(dt: dt, desiredSpeed: advance, settleOverscroll: !scroll.dragging)
        holdOpeningLine(panelHeight: panelHeight, targetHeight: settings.height)
        noteOpening()
        if settings.loopScript, scroll.atEnd, speed > 0, !scroll.dragging, scroll.cueTarget == nil {
            scroll.offset = 0
        }
        resolvePendingCue()
        updateCurrentCue()
    }

    private func beginLive() {
        phase = .live
        collapsed = false
        PrompterController.instance?.syncTargets()
        let settings = AppModel.shared.settings
        let wantsMic = settings.scrollMode == .voice || settings.noiseSuppression || (settings.adaptiveTempo && settings.scrollMode == .continuous)
        guard wantsMic, !ownedPreview else { return }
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
        let paused = latchedPause || scroll.dragging || manualHold > 0 || collapsed || ownedPreview
        if paused { return 0 }
        if settings.scrollMode == .manual { return 0 }
        if settings.scrollMode == .voice && !voiceDenied {
            if VoiceMonitor.shared.running {
                return ScrollPolicy.pointsPerSecond(
                    mode: .voice,
                    base: settings.speed,
                    voiceOpen: voiceGateOpen,
                    paused: false,
                    adaptive: settings.adaptiveTempo,
                    level: voiceLevel
                )
            }
            if silenceHint == nil { return 0 }
            return settings.speed
        }
        let mode: ScrollMode = settings.scrollMode == .voice ? .continuous : settings.scrollMode
        return ScrollPolicy.pointsPerSecond(
            mode: mode,
            base: settings.speed,
            voiceOpen: false,
            paused: false,
            adaptive: settings.adaptiveTempo,
            level: voiceLevel
        )
    }

    private func parkProgress() {
        guard let id = AppModel.shared.scripts.selectedID else { return }
        var map = UserDefaults.standard.dictionary(forKey: Self.resumeKey) as? [String: Double] ?? [:]
        map[id.uuidString] = scroll.offset
        UserDefaults.standard.set(map, forKey: Self.resumeKey)
    }

    func storedOffset() -> Double? {
        guard let id = AppModel.shared.scripts.selectedID else { return nil }
        let map = UserDefaults.standard.dictionary(forKey: Self.resumeKey) as? [String: Double]
        guard let value = map?[id.uuidString], value > 8 else { return nil }
        return value
    }

    private func recordSessionIfNeeded() {
        guard recordingSession, let started = sessionStartedAt else {
            recordingSession = false
            sessionStartedAt = nil
            return
        }
        recordingSession = false
        sessionStartedAt = nil
        let duration = max(0, Date().timeIntervalSince(started))
        guard duration >= 1, let script = AppModel.shared.scripts.selected else { return }
        let progress = scroll.maxOffset > 1 ? min(max(scroll.displayOffset / scroll.maxOffset, 0), 1) : 1
        let words = TextLayout.wordCount(script.body)
        let pace = HistoryLog.pace(words: words, progress: progress, duration: duration)
        AppModel.shared.scripts.record(
            SessionRecord(
                scriptID: script.id,
                scriptTitle: script.title,
                startedAt: started,
                endedAt: Date(),
                duration: duration,
                progress: progress,
                averagePace: pace
            )
        )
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
