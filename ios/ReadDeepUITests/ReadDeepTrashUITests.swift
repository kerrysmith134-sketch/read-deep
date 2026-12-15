import XCTest

/// End-to-end 30-day trash: delete from card detail, find it in 最近删除, restore.
/// Starts from the archive screenshot route so no onboarding is involved; the
/// test restores what it deletes, leaving the seed intact for later suites.
final class ReadDeepTrashUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDeleteCardThenRestoreFromTrash() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "archive"]
        app.launch()

        XCTAssertTrue(app.buttons["archive.card.0"].waitForExistence(timeout: 25))
        app.buttons["archive.card.0"].tap()

        let delete = app.buttons["cardDetail.delete"]
        var swipes = 0
        while !delete.exists && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "card detail has no delete action")
        if !delete.isHittable {
            app.swipeUp()
        }
        delete.tap()

        let move = app.buttons["移到最近删除"]
        XCTAssertTrue(move.waitForExistence(timeout: 5), "confirmation did not appear")
        move.tap()

        XCTAssertTrue(app.buttons["archive.trash"].waitForExistence(timeout: 12),
                      "deleting a card should expose 最近删除")
        app.buttons["archive.trash"].tap()
        XCTAssertTrue(app.staticTexts["最近删除"].firstMatch.waitForExistence(timeout: 10))

        let restore = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'trash.restore.'"))
            .firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 8))
        restore.tap()
        XCTAssertTrue(app.staticTexts["没有最近删除的卡"].waitForExistence(timeout: 10),
                      "restoring the only deleted card should empty the trash")
    }
}
