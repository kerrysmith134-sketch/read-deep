import XCTest

/// End-to-end proof for the per-card memory consent slice: the "AI 记得什么"
/// switch persists across launches, and the next session's data-scope sheet
/// shows one fewer eligible card.
final class ReadDeepMemoryConsentUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func waitForValue(_ element: XCUIElement, _ value: String, timeout: TimeInterval = 8) {
        let predicate = NSPredicate(format: "value == %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "switch value did not become \(value)")
    }

    func testDisabledCardPersistsAndNarrowsNextSessionScope() {
        addTeardownBlock {
            // Restore the shared simulator state even if an assertion fails.
            let cleanup = XCUIApplication()
            cleanup.launchArguments = ["-screen", "memory", "-resetMemoryConsent"]
            cleanup.launch()
            _ = cleanup.staticTexts["AI 记得什么"].firstMatch.waitForExistence(timeout: 20)
            cleanup.terminate()
        }

        var app = launch(["-screen", "memory", "-resetMemoryConsent"])
        XCTAssertTrue(
            app.staticTexts["AI 记得什么"].firstMatch.waitForExistence(timeout: 25),
            "AI 记得什么 page did not appear"
        )
        let switches = app.switches
        XCTAssertGreaterThanOrEqual(switches.count, 2, "expected two seeded cards")
        let first = switches.element(boundBy: 0)
        waitForValue(first, "1")
        first.tap()
        waitForValue(first, "0")

        app.terminate()
        app = launch(["-screen", "memory"])
        XCTAssertTrue(app.staticTexts["AI 记得什么"].firstMatch.waitForExistence(timeout: 25))
        let persisted = app.switches.element(boundBy: 0)
        waitForValue(persisted, "0")

        app.terminate()
        app = launch(["-screen", "scope"])
        XCTAssertTrue(app.staticTexts["本次发送"].firstMatch.waitForExistence(timeout: 25))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "1 张旧卡"))
                .firstMatch
                .waitForExistence(timeout: 8),
            "the session should only offer the one remaining card"
        )
    }
}
