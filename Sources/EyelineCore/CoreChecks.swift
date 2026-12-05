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
        expect(settings.width == 320 && settings.height == 150, "size clamp")
        expect(settings.textSize == 16 && settings.speed == 12, "text and speed clamp")
        expect(settings.sensitivity == 1, "sensitivity clamp")
        let data = try? JSONEncoder().encode(PrompterSettings.default)
        let decoded = data.flatMap { try? JSONDecoder().decode(PrompterSettings.self, from: $0) }
        expect(decoded.map { $0 == PrompterSettings.default } == true, "settings round trip")

        let welcome = ScriptMarkup.parse(SampleScript.body)
        expect(welcome.cues.map(\.title) == ["Open", "Pace", "Jump to another cue when the room turns.", "Close"], "welcome \(welcome.cues.map(\.title))")

        return failures
    }
}
