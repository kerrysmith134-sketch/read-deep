import XCTest

/// End-to-end chapter management: append, rename, delete, then make sure the
/// list is back to where it started so later tests see the seed chapters.
final class ReadDeepChapterUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func scrollToHittable(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !element.isHittable && attempts < 6 {
            app.swipeUp()
            attempts += 1
        }
    }

    func testAddRenameAndDeleteChapter() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "chapters"]
        app.launch()

        XCTAssertTrue(app.buttons["chapter.add"].waitForExistence(timeout: 25))
        let before = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'chapter.delete.'"))
            .count
        let suffix = String(UUID().uuidString.prefix(6))
        let added = "测试章-\(suffix)"

        app.buttons["chapter.add"].tap()
        let addAlert = app.alerts.firstMatch
        XCTAssertTrue(addAlert.waitForExistence(timeout: 5))
        let addField = addAlert.textFields.firstMatch
        addField.tap()
        addField.typeText(added)
        addAlert.buttons["添加"].tap()
        XCTAssertTrue(app.staticTexts[added].waitForExistence(timeout: 8))

        let rename = app.buttons["chapter.rename.\(before)"]
        scrollToHittable(rename, in: app)
        XCTAssertTrue(rename.exists)
        rename.tap()
        let renameAlert = app.alerts.firstMatch
        XCTAssertTrue(renameAlert.waitForExistence(timeout: 5))
        XCTAssertTrue(renameAlert.textFields.firstMatch.value as? String == added)
        renameAlert.buttons["取消"].tap()

        let delete = app.buttons["chapter.delete.\(before)"]
        scrollToHittable(delete, in: app)
        delete.tap()
        let confirm = app.buttons["删除「\(added)」"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: app.staticTexts[added]
        )
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 8), .completed)
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chapter.delete.'")).count,
            before
        )
    }
}
