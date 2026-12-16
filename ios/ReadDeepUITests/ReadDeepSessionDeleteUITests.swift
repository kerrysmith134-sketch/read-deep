import XCTest

/// The book detail now lists past sessions; deleting one removes its turns but
/// leaves thought cards alone. This test deletes the single seeded session.
final class ReadDeepSessionDeleteUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDeleteOneSessionFromBookDetail() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "bookDetail"]
        app.launch()

        let deletes = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'book.session.delete.'")
        )
        let before = deletes.count
        XCTAssertGreaterThanOrEqual(before, 1, "the seeded session should be listed")

        let first = deletes.firstMatch
        for _ in 0..<8 where !first.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(first.isHittable)
        first.tap()

        let confirm = app.buttons["删除这次记录"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        let deadline = Date().addingTimeInterval(8)
        while deletes.count == before && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertEqual(deletes.count, before - 1, "the deleted session should leave the list")
    }
}
