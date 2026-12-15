import Foundation

enum CoreChecks {
    static func failures() -> [String] {
        var failures: [String] = []
        func expect(_ condition: Bool, _ message: String) {
            if !condition { failures.append(message) }
        }

        let parsed = ScriptMarkup.parse(
            """
            Intro before the first cue.

            # Open
            Look into the lens.

            #Pace
            Speak, and it moves.

            ---
            # Close
            Done.

            --
            not a divider
            ***
            After the rule
            """
        )
        let titles = parsed.cues.map(\.title)
        expect(titles == ["Intro before the first cue.", "Open", "Pace", "Close", "After the rule"], "cues were \(titles)")
        expect(parsed.lines.contains(where: { $0.kind == .divider }), "missing divider line")
        expect(parsed.lines.contains(where: { $0.kind == .text && $0.text == "not a divider" }), "short rule became a divider")
        expect(ScriptMarkup.parse("").cues.isEmpty, "empty script")
        expect(ScriptMarkup.parse("Just a line.").cues.map(\.title) == ["Just a line."], "implicit cue")

        let crlf = ScriptMarkup.parse("# One\r\nHello\r\n---\r\nTwo")
        expect(crlf.cues.map(\.title) == ["One", "Two"], "crlf cues \(crlf.cues.map(\.title))")
        expect(crlf.lines.first?.utf16Offset == 0, "first offset")

        let hash = ScriptMarkup.parse("#Heading\nSee #1 tomorrow")
        expect(hash.cues.map(\.title) == ["Heading"], "hash cues \(hash.cues.map(\.title))")
        expect(hash.lines.contains(where: { $0.text == "See #1 tomorrow" }), "inline hash")

        var scroll = ScrollModel(contentHeight: 1000, viewportHeight: 200)
        for _ in 0..<30 {
            scroll.tick(dt: 1.0 / 60.0, desiredSpeed: 40, settleOverscroll: true)
        }
        expect(scroll.offset > 6 && scroll.offset < 22, "eased offset \(scroll.offset)")
        for _ in 0..<300 {
            scroll.tick(dt: 1.0 / 60.0, desiredSpeed: 400, settleOverscroll: true)
        }
        expect(scroll.offset == scroll.maxOffset, "clamped \(scroll.offset) max \(scroll.maxOffset)")
        expect(scroll.atEnd, "should be at end")

        scroll.drag(by: 80)
        expect(scroll.overscroll > 0, "overscroll missing")
        expect(scroll.displayOffset - scroll.maxOffset < 80, "rubber band \(scroll.displayOffset)")
        expect(scroll.displayOffset > scroll.maxOffset, "rubber band should move")
        let band = rubberBand(excess: 100, dimension: 200)
        expect(band > 0 && band < 100, "band \(band)")

        scroll.endDrag()
        for _ in 0..<90 {
            scroll.tick(dt: 1.0 / 60.0, desiredSpeed: 0, settleOverscroll: true)
        }
        expect(scroll.overscroll == 0, "overscroll settled \(scroll.overscroll)")

        scroll.jump(to: 100)
        for _ in 0..<180 {
            scroll.tick(dt: 1.0 / 60.0, desiredSpeed: 0, settleOverscroll: true)
        }
        expect(abs(scroll.offset - 100) < 1, "jump landed on \(scroll.offset)")
        expect(scroll.cueTarget == nil, "jump target cleared")

        var gate = VoiceGate()
        expect(gate.update(level: 0.05, threshold: 0.12, dt: 0.1) == false, "gate stayed closed")
        expect(gate.update(level: 0.2, threshold: 0.12, dt: 0.016), "gate opened")
        expect(gate.update(level: 0.05, threshold: 0.12, dt: 0.05), "brief dip stays open")
        var closed = true
        for _ in 0..<20 {
            closed = gate.update(level: 0.01, threshold: 0.12, dt: 0.05)
        }
        expect(closed == false, "gate closed after silence")
        expect(voiceThreshold(sensitivity: 0) > voiceThreshold(sensitivity: 1), "sensitivity direction")
        let quiet = normalizedVoiceLevel(rms: 0, gainBoost: false)
        let loud = normalizedVoiceLevel(rms: 0.4, gainBoost: true)
        expect(quiet == 0 && loud > 0.5 && loud < 1, "level map \(quiet) \(loud)")

        expect(SpeedSteps.next(after: 8) == 12, "next speed")
        expect(SpeedSteps.previous(before: 8) == 8, "speed floor")
        expect(SpeedSteps.next(after: 128) == 128, "speed ceiling")
        expect(SpeedSteps.nearest(41) == 40, "nearest speed")

        var spring = DampedSpring(value: 0, target: 240, response: 0.42, dampingFraction: 0.84)
        for _ in 0..<300 {
            spring.step(1.0 / 120.0)
        }
        expect(spring.settled && spring.value == 240, "spring \(spring.value) v \(spring.velocity)")

        var settings = PrompterSettings(width: 10, height: 10, textSize: 4, speed: 13, sensitivity: 4)
        settings.sanitize()
        expect(settings.width == 180 && settings.height == 120, "size clamp")
        expect(settings.textSize == 16 && settings.speed == 12, "text and speed clamp")
        expect(settings.sensitivity == 1, "sensitivity clamp")
        let data = try? JSONEncoder().encode(PrompterSettings.default)
        let decoded = data.flatMap { try? JSONDecoder().decode(PrompterSettings.self, from: $0) }
        expect(decoded.map { $0 == PrompterSettings.default } == true, "settings round trip")

        let legacy: [String: Any] = [
            "width": 500,
            "height": 240,
            "textSize": 28,
            "textColor": ["red": 0.96, "green": 0.96, "blue": 0.97],
            "beamColor": ["red": 0.47, "green": 0.64, "blue": 1.0],
            "speed": 40,
            "voiceEnabled": true,
            "sensitivity": 0.4,
            "gainBoost": false,
            "microphoneID": "",
            "countdownEnabled": false,
            "mirrorText": true,
            "loopScript": false,
            "invertTrackpad": false,
            "alignment": "leading",
            "floating": true,
        ]
        let legacyData = try? JSONSerialization.data(withJSONObject: legacy)
        let migrated = legacyData.flatMap { try? JSONDecoder().decode(PrompterSettings.self, from: $0) }
        expect(migrated?.width == 500 && migrated?.height == 240, "legacy size")
        expect(migrated?.autoFit == true && migrated?.margin == 28, "legacy presentation defaults")
        expect(migrated?.scrollMode == .voice, "legacy voice mode")
        expect(migrated?.countdownSeconds == 0 && migrated?.countdownEnabled == false, "legacy countdown off")
        expect(migrated?.mirrorText == true && migrated?.alignment == .leading, "legacy text")
        expect(migrated?.hideFromCapture == true, "capture stays hidden")

        let libraryJSON = """
        {"version":1,"scripts":[{"id":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE","title":"Old","body":"Hello","createdAt":0,"updatedAt":1}],"selectedID":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"}
        """.data(using: .utf8)
        let library = libraryJSON.flatMap { try? JSONDecoder().decode(ScriptLibrary.self, from: $0) }
        expect(library?.scripts.count == 1 && library?.scripts.first?.pinned == false, "legacy script")
        expect(library?.folders.isEmpty == true && library?.versions.isEmpty == true, "legacy library extras")

        let layoutFailures = TextLayout.auditFailures()
        expect(layoutFailures.isEmpty, layoutFailures.joined(separator: " | "))

        let guide = TextLayout.placeGuide(viewport: 220, lineHeight: 40, fadeAmount: 0.8, visibleLines: 0)
        expect(guide.fullyVisible, "reading line visible")
        expect(guide.bandTop + guide.bandHeight <= 220.01, "band inside the panel")
        let opened = TextLayout.openingOffset(firstLineTop: guide.bandTop, guide: guide.bandTop)
        expect(opened == 0, "a new session starts with the first line on the marker, not mid-script")
        expect(
            TextLayout.openingLineIsOnMarker(firstLineTop: guide.bandTop, lineHeight: 40, guide: guide.bandTop, offset: opened),
            "opening line covers the marker"
        )
        let rescued = TextLayout.openingOffset(firstLineTop: 0, guide: 90)
        expect(rescued == 0, "a new play does not restore a measured offset")
        expect(TextLayout.openingOffset(firstLineTop: 740, guide: 90) == 0, "a screen-space measurement must not skip rows")
        expect(!TextLayout.mayAdvance(isLive: false, holdingOpeningLine: true), "countdown does not scroll")
        expect(!TextLayout.mayAdvance(isLive: true, holdingOpeningLine: true), "hold the first line until the panel is full size")
        expect(TextLayout.mayAdvance(isLive: true, holdingOpeningLine: false), "scroll only after the first line is seated")
        expect(
            TextLayout.openingLineIsOnMarker(firstLineTop: guide.bandTop, lineHeight: 40, guide: guide.bandTop, offset: 0),
            "padding the first line to the marker needs no extra scroll"
        )

        expect(ScrollPolicy.pointsPerSecond(mode: .manual, base: 40, voiceOpen: true, paused: false, adaptive: true, level: 1) == 0, "manual holds")
        expect(ScrollPolicy.pointsPerSecond(mode: .voice, base: 40, voiceOpen: false, paused: false, adaptive: true, level: 0.8) == 0, "voice waits")
        let talking = ScrollPolicy.pointsPerSecond(mode: .voice, base: 40, voiceOpen: true, paused: false, adaptive: true, level: 1)
        expect(talking > 40 && talking < 60, "adaptive tempo \(talking)")
        expect(ScrollPolicy.pointsPerSecond(mode: .continuous, base: 40, voiceOpen: false, paused: true, adaptive: false, level: 0) == 0, "pause")
        expect(ScrollPolicy.pointsPerSecond(mode: .continuous, base: 40, voiceOpen: false, paused: false, adaptive: true, level: 0) == 40, "quiet continuous")

        var floor = NoiseFloor()
        var cleaned = 0.0
        for _ in 0..<30 {
            cleaned = floor.cleaned(level: 0.08, dt: 0.05, enabled: true)
        }
        expect(floor.floor > 0.05 && cleaned < 0.03, "noise floor \(floor.floor) cleaned \(cleaned)")
        let spike = floor.cleaned(level: 0.6, dt: 0.02, enabled: true)
        expect(spike > 0.4 && spike < 0.6, "speech still passes \(spike)")

        expect(VersionCompare.isNewer("0.2.0", than: "0.1.2"), "0.2 is newer")
        expect(!VersionCompare.isNewer("v0.2.0", than: "0.2.0"), "same version")
        expect(VersionCompare.isNewer("0.2.10", than: "0.2.9"), "numeric parts")
        expect(!VersionCompare.isNewer("0.1.9", than: "0.2.0"), "older")

        let scriptID = UUID()
        var versions: [ScriptVersion] = []
        versions = HistoryLog.appendVersion(existing: versions, scriptID: scriptID, title: "A", body: "One", now: Date(timeIntervalSince1970: 1))
        versions = HistoryLog.appendVersion(existing: versions, scriptID: scriptID, title: "A", body: "One", now: Date(timeIntervalSince1970: 2))
        expect(versions.count == 1, "duplicate version skipped")
        for index in 0..<45 {
            versions = HistoryLog.appendVersion(
                existing: versions,
                scriptID: scriptID,
                title: "A",
                body: "Edit \(index)",
                now: Date(timeIntervalSince1970: Double(index + 3)),
                limit: 40
            )
        }
        expect(versions.filter { $0.scriptID == scriptID }.count == 40, "version cap")
        expect(versions.last?.body == "Edit 44", "newest kept")
        let other = UUID()
        versions = HistoryLog.appendVersion(existing: versions, scriptID: other, title: "B", body: "Keep", now: Date(timeIntervalSince1970: 90), limit: 40)
        expect(versions.contains { $0.scriptID == other }, "other script kept")

        var sessions: [SessionRecord] = []
        for index in 0..<5 {
            sessions = HistoryLog.appendSession(
                existing: sessions,
                session: SessionRecord(
                    scriptID: scriptID,
                    scriptTitle: "A",
                    startedAt: Date(timeIntervalSince1970: Double(index)),
                    endedAt: Date(timeIntervalSince1970: Double(index) + 30),
                    duration: 30,
                    progress: 0.5,
                    averagePace: 10
                ),
                limit: 3
            )
        }
        expect(sessions.count == 3, "session cap \(sessions.count)")
        let pace = HistoryLog.pace(words: 120, progress: 0.5, duration: 60)
        expect(abs(pace - 60) < 0.01, "pace \(pace)")

        var presetSettings = PrompterSettings()
        presetSettings.apply(LookPreset.rig)
        expect(presetSettings.mirrorText && presetSettings.glow == .signal && presetSettings.visibleLines == 5, "rig preset")
        presetSettings.apply(percent: 120)
        expect(abs(presetSettings.width - 816) < 0.1 && abs(presetSettings.height - 360) < 0.1, "size preset")

        let welcome = ScriptMarkup.parse(SampleScript.body)
        expect(welcome.cues.map(\.title) == ["Open", "Pace", "Jump to another cue when the room turns.", "Close"], "welcome \(welcome.cues.map(\.title))")

        return failures
    }
}
