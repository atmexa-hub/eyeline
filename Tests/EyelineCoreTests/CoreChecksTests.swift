import XCTest
@testable import EyelineCore

final class CoreChecksTests: XCTestCase {
    func testInvariants() {
        let failures = CoreChecks.failures()
        XCTAssertEqual(failures, [], failures.joined(separator: "\n"))
    }
}
