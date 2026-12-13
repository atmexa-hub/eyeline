import AppKit
import XCTest

final class PrompterUITests: XCTestCase {
    private func launch(width: Int, height: Int) throws -> XCUIApplication {
        let path = try String(contentsOf: URL(fileURLWithPath: "/tmp/eyeline-app-path"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = XCUIApplication(bundleIdentifier: "com.eyeline.app")
        if existing.state != .notRunning {
            existing.terminate()
            let deadline = Date().addingTimeInterval(6)
            while existing.state != .notRunning, Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.arguments = ["--uitest", "--uitest-width", "\(width)", "--uitest-height", "\(height)"]
        config.environment = [
            "EYELINE_CAPTURE_VISIBLE": "1",
            "EYELINE_UITEST": "1",
            "EYELINE_UITEST_WIDTH": "\(width)",
            "EYELINE_UITEST_HEIGHT": "\(height)",
        ]
        let opened = expectation(description: "Eyeline opened")
        var openError: Error?
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: config) { _, error in
            openError = error
            opened.fulfill()
        }
        wait(for: [opened], timeout: 15)
        let app = XCUIApplication(bundleIdentifier: "com.eyeline.app")
        let start = app.buttons["Start"]
        if openError != nil || !start.waitForExistence(timeout: 12) {
            save("missing-start")
            let note = (try? String(contentsOfFile: "/tmp/eyeline-windows.txt", encoding: .utf8)) ?? ""
            XCTFail("the dashboard Start button did not appear (\(openError?.localizedDescription ?? "opened"))\n\(note)\n\(app.debugDescription)")
        }
        return app
    }

    private func postClick(_ point: CGPoint, pid: pid_t) {
        CGWarpMouseCursorPosition(point)
        let source = CGEventSource(stateID: .combinedSessionState)
        guard let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left) else { return }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        down.postToPid(pid)
        up.postToPid(pid)
    }

    private func shotsDirectory() -> URL {
        let path = (try? String(contentsOf: URL(fileURLWithPath: "/tmp/eyeline-shots-path"), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "/tmp/eyeline-uitest"
        let url = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func save(_ name: String) {
        let image = XCUIScreen.main.screenshot().image
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: shotsDirectory().appendingPathComponent("\(name).png"))
        if let note = try? String(contentsOfFile: "/tmp/eyeline-marker.txt", encoding: .utf8) {
            try? note.write(to: shotsDirectory().appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
        }
    }

    private func marker(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "eyeline.markerLine").firstMatch
    }

    private func prompter(_ app: XCUIApplication) -> XCUIElement {
        app.windows.matching(identifier: "eyeline.prompter").firstMatch
    }

    private func startAndWaitForFirstLine(_ app: XCUIApplication, shot name: String) {
        let start = app.buttons["Start"]
        start.click()
        let line = marker(app)
        XCTAssertTrue(line.waitForExistence(timeout: 8))
        // Countdown is 2s, then the panel springs to its real size. Assert only after that.
        let ready = Date().addingTimeInterval(5.5)
        while Date() < ready {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        save(name)
        let note = (try? String(contentsOfFile: "/tmp/eyeline-marker.txt", encoding: .utf8)) ?? ""
        XCTAssertEqual(line.label, "OPENING", "after the countdown the marker showed “\(line.label)” \(note)")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(line.label, "OPENING", "the script left the first line \(note)")
    }

    func testFirstLineAtSmallMediumAndLarge() throws {
        for size in [(name: "small", width: 420, height: 220), (name: "medium", width: 680, height: 320), (name: "large", width: 1100, height: 520)] {
            let app = try launch(width: size.width, height: size.height)
            startAndWaitForFirstLine(app, shot: "marker-\(size.name)")
            app.terminate()
        }
    }

    func testHoverBarStopsThePrompter() throws {
        let app = try launch(width: 680, height: 320)
        startAndWaitForFirstLine(app, shot: "before-hover")
        let bottom = app.descendants(matching: .any).matching(identifier: "eyeline.panelBottom").firstMatch
        XCTAssertTrue(bottom.waitForExistence(timeout: 4))
        bottom.hover()
        let stop = app.buttons["eyeline.stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 4), "the hover bar Stop button did not appear")
        save("hover-bar")
        let frame = stop.frame
        stop.hover()
        let mouse = NSEvent.mouseLocation
        let screenHeight = NSScreen.screens.map(\.frame.maxY).max() ?? frame.maxY
        postClick(CGPoint(x: mouse.x, y: screenHeight - mouse.y), pid: app.processIdentifier)
        if marker(app).exists {
            postClick(CGPoint(x: frame.midX, y: frame.midY), pid: app.processIdentifier)
        }
        if marker(app).exists {
            postClick(mouse, pid: app.processIdentifier)
        }
        let markerGone = marker(app)
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: markerGone)
        let result = XCTWaiter.wait(for: [closed], timeout: 4)
        let stopped = (try? String(contentsOfFile: "/tmp/eyeline-stopped", encoding: .utf8)) ?? "not stopped"
        if result != .completed {
            XCTFail("stop did not close the prompter (frame \(frame), \(stopped))")
        }
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 4), "the dashboard did not remain (\(stopped))")
        save("after-stop")
    }
}
