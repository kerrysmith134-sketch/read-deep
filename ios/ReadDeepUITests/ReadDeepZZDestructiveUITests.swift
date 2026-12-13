import XCTest

/// Destructive delete-all checks live in their own class, named to sort after
/// every other suite: once `-clearAll` runs, the demo seed never returns, so
/// these must be the last tests in an invocation.
final class ReadDeepZZDestructiveUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// "Delete all data" must also remove the saved BYOK Key and every local
    /// record, and must not re-seed on the next launch.
    func testClearAllRemovesSavedKeyAndSeed() {
        launch(["-resetOnboarding"])
        let cont = app.buttons["onboarding.continue"]
        XCTAssertTrue(cont.waitForExistence(timeout: 8))
        cont.tap()
        cont.tap()
        let key = app.secureTextFields["onboarding.key"]
        XCTAssertTrue(key.waitForExistence(timeout: 8))
        key.tap()
        key.typeText("sk-clearall-not-a-real-key-4321")
        app.buttons["onboarding.saveKey"].tap()
        cont.tap()
        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 15))

        app.terminate()
        launch(["-clearAll"])
        XCTAssertTrue(app.staticTexts["书架还是空的"].waitForExistence(timeout: 20), "清空后没有回到空书架")
        let settingsTab = app.buttons["tab.settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 10))
        settingsTab.tap()
        let status = app.staticTexts["settings.keyStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "还没配置", "清空全部数据后 Key 仍在：\(status.label)")
        XCTAssertFalse(app.staticTexts["settings.keyMasked"].exists)
        shot("dd-clearall-key-gone")
    }

    /// P2-3 regression: sessions, turns and cards are gone, and relaunching does
    /// not re-seed the demo shelf.
    func testDeleteAllDataStaysEmptyAfterRelaunch() {
        launch(["-clearAll", "-screen", "shelf"])
        XCTAssertTrue(
            app.staticTexts["书架还是空的"].waitForExistence(timeout: 25),
            "清空后没有回到空书架"
        )
        shot("clear-all-empty")
        app.terminate()

        launch(["-screen", "shelf"])
        XCTAssertTrue(
            app.staticTexts["书架还是空的"].waitForExistence(timeout: 25),
            "重启后演示数据被重新播种"
        )
        XCTAssertFalse(app.staticTexts["乡土中国"].exists)
        shot("clear-all-empty-relaunch")
    }
}
