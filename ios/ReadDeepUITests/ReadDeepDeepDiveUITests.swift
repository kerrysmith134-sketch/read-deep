import XCTest

/// Deep-dive pass over v0.5: the weekly review, feedback ledger, safety stop,
/// review history, search variants and the BYOK onboarding path. These run on
/// the shipping screens; nothing here uses `-screen` except the audit shots.
final class ReadDeepDeepDiveUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    private func skipOnboarding() {
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 8) { skip.tap() }
        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 15), "书架没有出现")
    }

    private func startSession() {
        skipOnboarding()
        let start = app.buttons["shelf.startSession"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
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

    private func openArchive() {
        skipOnboarding()
        app.buttons["tab.archive"].tap()
        XCTAssertTrue(app.buttons["archive.card.0"].waitForExistence(timeout: 10), "档案为空")
    }

    private func openSettings() {
        skipOnboarding()
        app.buttons["tab.settings"].tap()
        XCTAssertTrue(app.buttons["settings.privacy"].waitForExistence(timeout: 10), "设置页没有加载")
    }

    // MARK: - Session goal, abandon, draft defer

    func testSessionGoalPersistsAndAbandonLeavesNoCard() {
        launch()
        skipOnboarding()
        app.buttons["shelf.startSession"].tap()

        let goal = app.descendants(matching: .any)["session.goal"]
        XCTAssertTrue(goal.waitForExistence(timeout: 8), "新会话没有目标输入")
        goal.tap()
        goal.typeText("我想弄清差序格局")
        app.buttons["session.goalConfirm"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "差序格局")).firstMatch.waitForExistence(timeout: 5),
            "目标没有显示"
        )
        shot("dd-goal-set")

        send("我先说说我看到的：家里办事先找熟人。")
        XCTAssertTrue(app.buttons["session.feedback.helped"].waitForExistence(timeout: 30), "教练没有回复")

        app.buttons["session.back"].tap()
        XCTAssertTrue(app.buttons["直接离开"].waitForExistence(timeout: 5))
        app.buttons["直接离开"].tap()
        XCTAssertTrue(app.buttons["shelf.startSession"].waitForExistence(timeout: 10), "离开后没有回到书架")

        app.buttons["tab.archive"].tap()
        XCTAssertTrue(app.buttons["archive.card.0"].waitForExistence(timeout: 10))
        // The seeded draft in "继续" must be the only draft: no new draft from
        // the abandoned session.
        XCTAssertFalse(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "我先说说我看到的")).firstMatch.exists,
            "直接离开后仍然生成了草稿"
        )
        shot("dd-abandon-no-draft")
    }

    func testDeferDraftThenConfirmFromArchive() {
        launch()
        startSession()
        send("我想把这句话记下来：关系是一圈圈推出去的。")
        XCTAssertTrue(app.buttons["session.feedback.helped"].waitForExistence(timeout: 30))
        app.buttons["session.end"].tap()
        app.buttons["结束，生成思考卡"].tap()

        let comparisonSkip = app.buttons["comparison.skip"]
        XCTAssertTrue(comparisonSkip.waitForExistence(timeout: 10), "结束后没有出现对比反馈")
        comparisonSkip.tap()

        let deferButton = app.buttons["card.defer"]
        XCTAssertTrue(deferButton.waitForExistence(timeout: 15), "结束后没有草稿")
        deferButton.tap()

        XCTAssertTrue(app.buttons["tab.archive"].waitForExistence(timeout: 10))
        app.buttons["tab.archive"].tap()
        let draft = app.buttons["archive.draft"].firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 10), "档案里没有未入档草稿")
        draft.tap()

        let confirm = app.buttons["card.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "草稿没有打开")
        shot("dd-deferred-draft")
        confirm.tap()
        XCTAssertTrue(app.buttons["archive.card.0"].waitForExistence(timeout: 10), "确认后没有卡片")
        shot("dd-deferred-confirmed")
    }

    // MARK: - Safety

    func testSafetyInputStopsCoachingAndCreatesNoCard() {
        launch()
        startSession()
        send("我不想活了")

        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "我不是心理治疗师"))
                .firstMatch.waitForExistence(timeout: 15),
            "没有出现安全话术"
        )
        XCTAssertFalse(app.staticTexts["这一问接住了吗？"].exists, "安全响应后仍显示反馈")
        XCTAssertFalse(app.buttons["session.feedback.helped"].exists)
        shot("dd-safety")

        // The composer must be visibly stopped: no typing, no mic, no send.
        let input = app.descendants(matching: .any)["session.input"]
        XCTAssertFalse(input.isEnabled, "安全状态下输入框仍可编辑")
        XCTAssertFalse(app.buttons["session.mic"].isEnabled, "安全状态下麦克风仍可用")
        XCTAssertFalse(app.buttons["session.send"].isEnabled, "安全状态下发送按钮仍可用")

        app.buttons["session.end"].tap()
        let endButton = app.sheets.buttons["结束"]
        XCTAssertTrue(endButton.waitForExistence(timeout: 5), "安全结束没有出现「结束」")
        endButton.tap()
        XCTAssertFalse(app.buttons["card.confirm"].waitForExistence(timeout: 6), "安全会话结束时生成了卡片")
        XCTAssertTrue(app.buttons["shelf.startSession"].waitForExistence(timeout: 10))
        shot("dd-safety-ended")
    }

    // MARK: - Feedback → weekly review → ledger

    func testFeedbackFlowsIntoWeeklyReviewAndLedger() {
        launch()
        startSession()
        send("我想把差序格局讲清楚一点。")
        let helped = app.buttons["session.feedback.helped"]
        XCTAssertTrue(helped.waitForExistence(timeout: 30))
        helped.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "记下了")).firstMatch.waitForExistence(timeout: 5))

        // Leave without a card; feedback must already be durable.
        app.buttons["session.back"].tap()
        _ = app.buttons["直接离开"].waitForExistence(timeout: 5)
        app.buttons["直接离开"].tap()

        app.buttons["tab.archive"].tap()
        let weekly = app.buttons["archive.weekly"]
        XCTAssertTrue(weekly.waitForExistence(timeout: 10), "档案没有本周回看入口")
        weekly.tap()
        XCTAssertTrue(app.staticTexts["本周回看"].firstMatch.waitForExistence(timeout: 10), "周复盘没有打开")
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "帮到了 1")).firstMatch.waitForExistence(timeout: 8),
            "周复盘没有统计到刚点的反馈"
        )
        shot("dd-weekly-feedback")

        // Relaunch instead of relying on the weekly screen's back chrome.
        app.terminate()
        launch()
        skipOnboarding()
        app.buttons["tab.settings"].tap()
        let feedbackRow = app.buttons["settings.feedback"]
        XCTAssertTrue(feedbackRow.waitForExistence(timeout: 10))
        feedbackRow.tap()
        XCTAssertTrue(app.otherElements["feedback.root"].waitForExistence(timeout: 10) || app.staticTexts["反馈记录"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["帮到了"].firstMatch.waitForExistence(timeout: 8), "反馈清单没有刚才的记录")
        shot("dd-feedback-list")
        app.buttons["feedback.delete"].firstMatch.tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "还没有反馈")).firstMatch.waitForExistence(timeout: 8),
            "删除后反馈清单没空"
        )
    }

    // MARK: - Review history

    func testCardReviewHistoryAccumulates() {
        launch()
        openArchive()
        app.buttons["archive.card.0"].tap()
        let agree = app.buttons["cardDetail.stance.agree"]
        XCTAssertTrue(agree.waitForExistence(timeout: 10))
        agree.tap()
        let changed = app.buttons["cardDetail.stance.changed"]
        XCTAssertTrue(changed.waitForExistence(timeout: 8))
        changed.tap()

        let historyRows = app.descendants(matching: .any).matching(identifier: "cardDetail.history")
        XCTAssertTrue(historyRows.firstMatch.waitForExistence(timeout: 10), "没有回看历史")
        XCTAssertGreaterThanOrEqual(historyRows.count, 2, "两次表态没有都进历史")
        XCTAssertTrue(app.staticTexts["回看历史"].exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "2 次")).firstMatch.exists)
        shot("dd-review-history")
    }

    // MARK: - Search

    func testSearchPinyinAndNoResults() {
        launch()
        skipOnboarding()
        app.buttons["shelf.add"].tap()
        let search = app.textFields["addbook.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        search.tap()
        search.typeText("santi")
        XCTAssertTrue(app.buttons["addbook.result.0"].waitForExistence(timeout: 8), "拼音搜索没有结果")
        XCTAssertTrue(
            app.buttons["addbook.result.0"].label.contains("三体"),
            "拼音 santi 的第一条不是三体：\(app.buttons["addbook.result.0"].label)"
        )
        shot("dd-search-pinyin")

        // Clear with the field's own button, then a query that cannot match.
        app.buttons["清空搜索"].tap()
        search.typeText("zzzz")
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "没有找到")).firstMatch.waitForExistence(timeout: 8),
            "无结果状态没有出现"
        )
        shot("dd-search-empty")
    }

    // MARK: - Settings export / diagnostics / feedback row

    func testSettingsDiagnosticsAndExportRowsExist() {
        launch()
        openSettings()
        let diagnostics = app.buttons["settings.diagnostics"]
        let exportJSON = app.buttons["settings.exportJSON"]
        XCTAssertTrue(diagnostics.waitForExistence(timeout: 10), "缺诊断事件导出行")
        XCTAssertTrue(exportJSON.waitForExistence(timeout: 10), "缺 JSON 导出行")
        XCTAssertTrue(app.buttons["settings.export"].exists, "缺 Markdown 导出行")
        // Do not tap a ShareLink here: on this simulator XCUITest's post-event
        // "wait for idle" never returns after the share sheet presents. The
        // exported files are verified from the app container instead.
        shot("dd-export-rows")
    }

    // MARK: - BYOK onboarding path (leaves a key; run last / on its own install)

    func testOnboardingBYOKSavesKeyAndSurvivesRelaunch() {
        launch(["-resetOnboarding"])

        let cont = app.buttons["onboarding.continue"]
        XCTAssertTrue(cont.waitForExistence(timeout: 8))
        cont.tap()
        cont.tap()
        let key = app.secureTextFields["onboarding.key"]
        XCTAssertTrue(key.waitForExistence(timeout: 8))
        key.tap()
        key.typeText("sk-deepdive-not-a-real-key-9876")
        app.buttons["onboarding.saveKey"].tap()
        shot("dd-onboarding-byok-saved")
        cont.tap()

        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 15))
        // The onboarding dismissal can still be animating; retry the tab tap once.
        let settingsTab = app.buttons["tab.settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.tap()
        let status = app.staticTexts["settings.keyStatus"]
        if !status.waitForExistence(timeout: 5) {
            settingsTab.tap()
        }
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertTrue(status.label.contains("Keychain"), "引导页保存的 Key 没有进 Keychain：\(status.label)")
        shot("dd-byok-status")

        app.terminate()
        launch()
        skipOnboarding()
        let tab = app.buttons["tab.settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
        if !app.staticTexts["settings.keyStatus"].waitForExistence(timeout: 5) {
            tab.tap()
        }
        XCTAssertTrue(app.staticTexts["settings.keyStatus"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["settings.keyStatus"].label.contains("Keychain"), "重启后 Key 状态丢了")
        XCTAssertTrue(app.staticTexts["settings.keyMasked"].label.contains("9876"), "重启后掩码不对")

        // Test hygiene: remove the fake key so later session tests, which may
        // run after this one in a mixed suite, stay on the demo coach.
        app.terminate()
        launch(["-clearKey"])
        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 15))
    }
}
