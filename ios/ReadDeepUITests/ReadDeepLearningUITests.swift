import XCTest

/// v0.7–v0.9 learning loop on the shipping screens: closing comparison,
/// preference proposal accept/dismiss, reader-case list control.
final class ReadDeepLearningUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    private func skipOnboarding() {
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 8) { skip.tap() }
        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 15))
    }

    private func startSession() {
        skipOnboarding()
        app.buttons["shelf.startSession"].tap()
        if app.buttons["session.goalSkip"].waitForExistence(timeout: 5) {
            app.buttons["session.goalSkip"].tap()
        }
        XCTAssertTrue(app.buttons["session.send"].waitForExistence(timeout: 10))
    }

    private func send(_ text: String) {
        let input = app.descendants(matching: .any)["session.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 8))
        input.tap()
        input.typeText(text)
        app.buttons["session.send"].tap()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Closing comparison (v0.9)

    /// End a session with ≥2 coach lines: the comparison step must appear before
    /// the card draft, accepting a best + worst writes two feedback records.
    func testClosingComparisonSubmitsTwoFeedbackRecords() {
        launch([])
        startSession()
        send("我把差序格局理解成关系像水波纹。")
        let helped = app.buttons["session.feedback.helped"]
        XCTAssertTrue(helped.waitForExistence(timeout: 30), "教练没有回复")
        helped.tap()

        app.buttons["session.end"].tap()
        app.buttons["结束，生成思考卡"].tap()

        XCTAssertTrue(app.buttons["comparison.skip"].waitForExistence(timeout: 10), "结束后没有出现对比反馈")
        XCTAssertTrue(app.staticTexts["这次哪一句帮到你了？"].firstMatch.exists)
        shot("learning-comparison")

        let best = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'comparison.best.'")).firstMatch
        XCTAssertTrue(best.waitForExistence(timeout: 8), "没有可选的最好一句")
        best.tap()
        let worstAll = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'comparison.worst.'"))
        XCTAssertGreaterThanOrEqual(worstAll.count, 1)
        worstAll.element(boundBy: worstAll.count - 1).tap()

        let save = app.buttons["comparison.save"]
        XCTAssertTrue(save.isEnabled, "选了句子后保存仍不可用")
        save.tap()

        XCTAssertTrue(app.buttons["card.confirm"].waitForExistence(timeout: 12), "提交对比后没有到卡片草稿")
        shot("learning-comparison-draft")
    }

    /// "这次不用" skips straight to the draft.
    func testClosingComparisonSkipGoesToDraft() {
        launch([])
        startSession()
        send("我想说说书里最打动我的一段。")
        XCTAssertTrue(app.buttons["session.feedback.helped"].waitForExistence(timeout: 30))
        app.buttons["session.end"].tap()
        app.buttons["结束，生成思考卡"].tap()
        let skip = app.buttons["comparison.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.buttons["card.confirm"].waitForExistence(timeout: 12))
    }

    // MARK: - Preference proposal (v0.8)

    func testPreferenceProposalAcceptAddsEnabledNote() {
        launch(["-screen", "session", "-seedPreference"])
        let accept = app.buttons["session.preferenceAccept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 20), "没有出现偏好提议卡")
        XCTAssertTrue(accept.isHittable, "偏好提议卡出现在屏外，用户看不到")
        shot("learning-preference-proposal")
        accept.tap()

        XCTAssertFalse(app.buttons["session.preferenceAccept"].waitForExistence(timeout: 4), "接受后提议卡仍在")
        // Settings now has one more observation (3 → 4).
        app.terminate()
        launch(["-screen", "settings"])
        XCTAssertTrue(app.buttons["settings.privacy"].waitForExistence(timeout: 20))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "4 条观察")).firstMatch.waitForExistence(timeout: 8),
            "接受偏好后观察数没有 +1"
        )
        shot("learning-preference-accepted")

        app.terminate()
        launch(["-screen", "session"])
        XCTAssertFalse(app.buttons["session.preferenceAccept"].waitForExistence(timeout: 5), "接受后重启又提议同一条")
    }

    func testPreferenceProposalDismissIsPersisted() throws {
        launch(["-screen", "session", "-seedPreference"])
        let dismiss = app.buttons["session.preferenceDismiss"]
        guard dismiss.waitForExistence(timeout: 20) else {
            // The accept test in this suite adds the same proposal text to the
            // notes, so this path only has a proposal on a fresh install.
            throw XCTSkip("偏好提议已被接受或已拒绝；请独立安装后单跑本用例")
        }
        dismiss.tap()
        XCTAssertFalse(app.buttons["session.preferenceDismiss"].waitForExistence(timeout: 4))

        app.terminate()
        // Relaunch without re-seeding: new evidence would be a new proposal id.
        launch(["-screen", "session"])
        XCTAssertTrue(app.buttons["session.send"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["session.preferenceDismiss"].waitForExistence(timeout: 5), "拒绝后重启又提议同一条")

        app.terminate()
        launch(["-screen", "settings"])
        XCTAssertTrue(app.buttons["settings.privacy"].waitForExistence(timeout: 10))
    }

    // MARK: - Reader cases (v0.7/v0.9)

    func testReaderCasesListToggleAndDelete() {
        launch(["-screen", "readerCases", "-seedPreference"])
        XCTAssertTrue(app.staticTexts["本读者案例"].firstMatch.waitForExistence(timeout: 20))

        let deletes = app.buttons.matching(identifier: "readerCases.delete")
        XCTAssertGreaterThanOrEqual(deletes.count, 3, "预置的读者案例没有出现")
        shot("learning-reader-cases")

        let before = deletes.count
        deletes.firstMatch.tap()
        let after = app.buttons.matching(identifier: "readerCases.delete").count
        XCTAssertEqual(after, before - 1, "删除一条案例后列表没有减少")

        // Global toggle off must survive a relaunch.
        let toggle = app.buttons["readerCases.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let beforeValue = toggle.value as? String
        toggle.tap()
        XCTAssertNotEqual(toggle.value as? String, beforeValue, "全局开关没有切换")

        app.terminate()
        launch(["-screen", "readerCases"])
        XCTAssertTrue(app.staticTexts["本读者案例"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertNotEqual(app.buttons["readerCases.toggle"].value as? String, beforeValue, "全局开关重启后没有保持")
    }

    /// With the library switched off, seeding cases must not show a proposal.
    func testReaderCasesDisabledSuppressesProposal() {
        launch(["-screen", "readerCases", "-seedPreference"])
        let toggle = app.buttons["readerCases.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 20))
        if (toggle.value as? String) == "已开启" { toggle.tap() }
        XCTAssertEqual(toggle.value as? String, "已关闭", "案例库开关没有打开/关闭成功")
        app.terminate()

        launch(["-screen", "session", "-seedPreference"])
        XCTAssertTrue(app.buttons["session.send"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["session.preferenceAccept"].waitForExistence(timeout: 5),
                       "关闭案例库后仍出现过偏好提议")
    }
}
