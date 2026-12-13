import AppKit
import XCTest

final class PrompterUITests: XCTestCase {
    private func launch(width: Int, height: Int) throws -> XCUIApplication {
        let path = try String(contentsOf: URL(fileURLWithPath: "/tmp/eyeline-app-path"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let app = XCUIApplication(url: URL(fileURLWithPath: path))
        app.launchArguments = ["--uitest", "--uitest-width", "\(width)", "--uitest-height", "\(height)"]
        app.launchEnvironment["EYELINE_CAPTURE_VISIBLE"] = "1"
        app.launchEnvironment["EYELINE_UITEST"] = "1"
        app.launchEnvironment["EYELINE_UITEST_WIDTH"] = "\(width)"
        app.launchEnvironment["EYELINE_UITEST_HEIGHT"] = "\(height)"
        app.launch()
        app.activate()
        let start = app.buttons["Start"]
        if !start.waitForExistence(timeout: 12) {
            save("missing-start")
            XCTFail("the dashboard Start button did not appear\n\(app.debugDescription)")
        }
        return app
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
        XCTAssertEqual(line.label, "OPENING", "after the countdown the marker showed “\(line.label)”")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(line.label, "OPENING", "the script left the first line")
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
        let panel = prompter(app)
        XCTAssertTrue(panel.waitForExistence(timeout: 4))
        let bottom = panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92))
        bottom.hover()
        let stop = app.buttons.matching(identifier: "eyeline.stop").firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 4), "the hover bar Stop button did not appear")
        save("hover-bar")
        stop.click()
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: panel)
        wait(for: [closed], timeout: 4)
        XCTAssertTrue(app.windows["Eyeline"].exists, "the dashboard closed with the prompter")
        save("after-stop")
    }
}
