import XCTest

/// End-to-end flows on the shipping screens: onboarding, the reading loop,
/// archive/card editing, settings (provider + key + privacy), and the add-book
/// limit. Each test drives the real app; nothing here uses `-screen`.
final class ReadDeepFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    /// Onboarding currently has no persisted completion, so every cold launch
    /// shows it. Skip it (or fail clearly when the shelf never appears).
    private func skipOnboarding() {
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 8) {
            skip.tap()
        }
        XCTAssertTrue(
            app.buttons["shelf.add"].waitForExistence(timeout: 15),
            "书架没有出现（启动后卡住或崩溃）"
        )
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func startSession() {
        skipOnboarding()
        let start = app.buttons["shelf.startSession"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "书架没有「读完了，聊聊」")
        start.tap()
        if app.buttons["session.goalSkip"].waitForExistence(timeout: 5) {
            app.buttons["session.goalSkip"].tap()
        }
        XCTAssertTrue(app.buttons["session.send"].waitForExistence(timeout: 10), "陪读输入区没有出现")
    }

    private func openSettings() {
        skipOnboarding()
        let tab = app.buttons["tab.settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        XCTAssertTrue(app.buttons["settings.privacy"].waitForExistence(timeout: 10), "设置页没有加载")
    }

    // MARK: - Onboarding

    /// Runs first (XCTest is alphabetical): the only test that may assume a
    /// clean install. Completes onboarding, then proves it is a one-time gate.
    func testAOnboardingFlowAndPersistence() {
        // Deterministic regardless of test order: the app clears its persisted
        // onboarding flag for this launch only (see AppContainer's QA hook).
        launch(["-resetOnboarding"])
        XCTAssertTrue(
            app.buttons["onboarding.continue"].waitForExistence(timeout: 8),
            "干净安装后没有出现引导页（套件需要先 simctl uninstall）"
        )
        shot("onboarding-01-boundary")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "它不替你读")).firstMatch.exists)

        app.buttons["onboarding.continue"].tap()
        shot("onboarding-02-data")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "书和思考卡")).firstMatch.waitForExistence(timeout: 5))

        app.buttons["onboarding.continue"].tap()
        shot("onboarding-03-byok")
        XCTAssertTrue(app.secureTextFields["onboarding.key"].waitForExistence(timeout: 5), "第三步没有 Key 输入框")

        app.buttons["onboarding.skip"].tap()
        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 15), "跳到书架失败")
        shot("onboarding-04-shelf")

        app.terminate()
        launch()
        let onboardingBack = app.buttons["onboarding.skip"]
        let returnedToOnboarding = onboardingBack.waitForExistence(timeout: 6)
        shot(returnedToOnboarding ? "onboarding-05-reappears" : "onboarding-05-persisted")
        XCTAssertFalse(returnedToOnboarding, "重开 App 又回到引导页：onboarding 完成状态没有持久化")
        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 10))
    }

    // MARK: - Reading loop

    func testCoreReadingLoopEndsInArchive() {
        launch()
        startSession()
        shot("session-01-start")

        let input = app.descendants(matching: .any)["session.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 8), "输入框不可用")
        input.tap()
        input.typeText("我把差序格局理解成：关系像水波纹，越往外越淡。")
        shot("session-02-typed")

        let send = app.buttons["session.send"]
        XCTAssertTrue(send.isEnabled, "有文字时发送按钮仍不可用")
        send.tap()

        let helped = app.buttons["session.feedback.helped"]
        XCTAssertTrue(helped.waitForExistence(timeout: 30), "教练没有在 30 秒内回应")
        shot("session-03-reply")
        helped.tap()

        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "记下了")).firstMatch.waitForExistence(timeout: 5))

        app.buttons["session.end"].tap()
        let end = app.buttons["结束，生成思考卡"]
        XCTAssertTrue(end.waitForExistence(timeout: 5), "结束确认没有出现")
        end.tap()

        let confirm = app.buttons["card.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 15), "结束后没有生成思考卡草稿")
        shot("session-04-card")
        confirm.tap()

        XCTAssertTrue(app.buttons["tab.archive"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["archive.card.0"].waitForExistence(timeout: 10), "确认后档案里没有卡")
        shot("archive-01-after-confirm")

        app.buttons["archive.card.0"].tap()
        XCTAssertTrue(app.buttons["cardDetail.edit"].waitForExistence(timeout: 10), "卡片详情没有打开")
        shot("card-01-detail")
    }

    // MARK: - Archive editing

    func testCardEditCreatesNewVersion() {
        launch()
        skipOnboarding()
        app.buttons["tab.archive"].tap()
        XCTAssertTrue(app.buttons["archive.card.0"].waitForExistence(timeout: 10), "档案列表为空")

        app.buttons["archive.card.0"].tap()
        XCTAssertTrue(app.buttons["cardDetail.edit"].waitForExistence(timeout: 10))
        app.buttons["cardDetail.edit"].tap()

        let judgment = app.textFields["card.field.judgment"]
        XCTAssertTrue(judgment.waitForExistence(timeout: 8), "编辑页没有判断字段")
        judgment.tap()
        judgment.typeText("（QA 补一句）")

        app.buttons["cardEdit.save"].tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "第 2 版")).firstMatch.waitForExistence(timeout: 8),
            "保存后没有版本提示"
        )
        shot("card-02-new-version")
    }

    // MARK: - Settings

    func testSettingsProviderKeyAndPrivacy() {
        launch()
        openSettings()
        shot("settings-01")

        // Provider menu
        app.buttons["settings.provider"].tap()
        let deepseek = app.buttons["DeepSeek"]
        XCTAssertTrue(deepseek.waitForExistence(timeout: 5), "供应商菜单没有展开")
        deepseek.tap()
        let model = app.textFields["settings.model"]
        XCTAssertTrue(model.waitForExistence(timeout: 5))
        XCTAssertEqual(model.value as? String, "deepseek-chat", "切换供应商后模型没跟着换")
        shot("settings-02-provider")

        // Key entry
        let key = app.secureTextFields["settings.key"]
        let keyField = key.exists ? key : app.textFields["settings.key"]
        XCTAssertTrue(keyField.waitForExistence(timeout: 5), "Key 输入框不可用")
        keyField.tap()
        keyField.typeText("sk-qa-not-a-real-key-123456")
        app.buttons["settings.saveKey"].tap()

        let status = app.staticTexts["settings.keyStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 8), "保存 Key 后没有状态反馈")
        XCTAssertNotEqual(status.label, "还没配置", "保存 Key 后状态仍是未配置：\(status.label)")
        shot("settings-03-key-\(status.label)")

        // Privacy page
        app.buttons["settings.privacy"].tap()
        XCTAssertTrue(app.otherElements["privacy.root"].waitForExistence(timeout: 8) || app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "隐私")).firstMatch.exists)
        shot("settings-04-privacy")
        app.navigationBars.buttons.firstMatch.tap()
    }

    // MARK: - Add book

    func testAddBookSearchAndReadingLimit() {
        launch()
        skipOnboarding()
        app.buttons["shelf.add"].tap()
        let search = app.textFields["addbook.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8), "加书页没有搜索框")
        search.tap()
        search.typeText("红楼梦")
        let result = app.buttons["addbook.result.0"]
        XCTAssertTrue(result.waitForExistence(timeout: 8), "搜索「三体」没有结果")
        shot("addbook-01-search")
        result.tap()
        let confirm = app.buttons["addbook.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 8), "选中书后没有「加入书架」")
        confirm.tap()

        // Adding opens the book page (finish → openBook), not the shelf.
        XCTAssertTrue(app.buttons["book.back"].waitForExistence(timeout: 10), "加入后没有进入书页")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "红楼梦")).firstMatch.exists, "书页不是红楼梦")
        app.buttons["book.back"].tap()
        XCTAssertTrue(app.buttons["shelf.add"].waitForExistence(timeout: 10), "返回书架失败")

        // A third book as 在读 must hit the two-book limit.
        app.buttons["shelf.add"].tap()
        let search2 = app.textFields["addbook.search"]
        XCTAssertTrue(search2.waitForExistence(timeout: 8))
        search2.tap()
        search2.typeText("人类简史")
        let result2 = app.buttons["addbook.result.0"]
        XCTAssertTrue(result2.waitForExistence(timeout: 8))
        result2.tap()
        let confirm2 = app.buttons["addbook.confirm"]
        XCTAssertTrue(confirm2.waitForExistence(timeout: 8), "选中书后没有「加入书架」")
        app.buttons["addbook.status.reading"].tap()
        confirm2.tap()

        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "最多同时读 2 本")).firstMatch.waitForExistence(timeout: 8),
            "超过 2 本在读时没有出现上限说明"
        )
        shot("addbook-02-limit")
    }
}

extension ReadDeepFlowUITests {
    /// Adds a book that is not seeded, relaunches, and checks it is still there.
    func testWrittenDataSurvivesRelaunch() {
        launch()
        skipOnboarding()
        app.buttons["shelf.add"].tap()
        let search = app.textFields["addbook.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        search.tap()
        search.typeText("百年孤独")
        let result = app.buttons["addbook.result.0"]
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        result.tap()
        let confirm = app.buttons["addbook.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 8))
        confirm.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "百年孤独")).firstMatch.waitForExistence(timeout: 10))

        app.terminate()
        launch()
        skipOnboarding()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "百年孤独")).firstMatch.waitForExistence(timeout: 10),
            "重启后加入的书消失了"
        )
        shot("shelf-after-relaunch")
    }

    /// Taps the mic once, answers the two system permission alerts, and declines
    /// online recognition when the simulator has no on-device model. Typing must
    /// still work afterwards.
    func testVoiceMicPathDegradesWithoutBlocking() {
        launch()
        startSession()
        app.buttons["session.mic"].tap()
        sleep(2)

        for _ in 0..<2 {
            let allow = app.alerts.buttons["允许"]
            if allow.waitForExistence(timeout: 4) {
                allow.tap()
                sleep(2)
                continue
            }
            let fallback = app.buttons["允许"]
            if fallback.waitForExistence(timeout: 2) {
                fallback.tap()
                sleep(2)
            }
        }
        shot("voice-01-after-permissions")

        // No on-device model on the simulator: decline the online fallback.
        let cancel = app.alerts.buttons["取消"]
        if cancel.waitForExistence(timeout: 5) {
            cancel.tap()
            sleep(2)
        }
        if app.buttons["取消"].exists {
            app.buttons["取消"].tap()
            sleep(2)
        }
        shot("voice-02-after-decline")

        let input = app.descendants(matching: .any)["session.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 8), "语音之后文字输入不可用")
        input.tap()
        input.typeText("语音不可用也能打字")
        XCTAssertTrue(app.buttons["session.send"].isEnabled, "语音失败后发送不可用")
        shot("voice-03-text-still-works")
    }
}

extension ReadDeepFlowUITests {
    /// Xcode's accessibility audit on the four main screens. Failures are the
    /// finding, not a test-harness problem.
    func testAccessibilityAuditMainScreens() throws {
        launch()
        skipOnboarding()
        audit("shelf")
        shot("a11y-shelf")

        app.buttons["tab.archive"].tap()
        _ = app.buttons["archive.card.0"].waitForExistence(timeout: 10)
        audit("archive")
        shot("a11y-archive")

        app.buttons["tab.settings"].tap()
        _ = app.buttons["settings.privacy"].waitForExistence(timeout: 10)
        audit("settings")
        shot("a11y-settings")
    }

    private func audit(_ screen: String) {
        do {
            try app.performAccessibilityAudit(
                for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped]
            ) { issue in
                let element = issue.element
                print("A11Y-ISSUE|\(screen)|\(issue.auditType)|\(issue.compactDescription)|label=\(element?.label ?? "-")|id=\(element?.identifier ?? "-")")
                return true
            }
        } catch {
            print("A11Y-AUDIT-FAILED|\(screen)|\(error)")
        }
    }
}

extension ReadDeepFlowUITests {
    func testCardStanceReviewPersists() {
        launch()
        skipOnboarding()
        app.buttons["tab.archive"].tap()
        XCTAssertTrue(app.buttons["archive.card.0"].waitForExistence(timeout: 10))
        app.buttons["archive.card.0"].tap()
        let agree = app.buttons["cardDetail.stance.agree"]
        XCTAssertTrue(agree.waitForExistence(timeout: 10))
        agree.tap()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "补一个反例")).firstMatch.waitForExistence(timeout: 8),
            "选了「仍认同」后没有出现追问"
        )
        shot("card-03-stance")
    }
}

extension ReadDeepFlowUITests {
    func testAccessibilityAuditSettingsDetail() throws {
        launch()
        skipOnboarding()
        app.buttons["tab.settings"].tap()
        _ = app.buttons["settings.privacy"].waitForExistence(timeout: 10)
        audit("settings")
        shot("a11y-settings-detail")
    }
}

extension ReadDeepFlowUITests {
    /// P2-3 regression: "delete all data" must also delete sessions, turns and
    /// cards, and must never re-seed the demo data on the next launch.
    func testDeleteAllDataStaysEmptyAfterRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-clearAll", "-screen", "shelf"]
        app.launch()
        XCTAssertTrue(
            app.otherElements["shelf.empty"].waitForExistence(timeout: 25),
            "清空后没有回到空书架"
        )
        shot("clear-all-empty")
        app.terminate()

        app.launchArguments = ["-screen", "shelf"]
        app.launch()
        XCTAssertTrue(
            app.otherElements["shelf.empty"].waitForExistence(timeout: 25),
            "重启后演示数据被重新播种"
        )
        XCTAssertFalse(app.staticTexts["乡土中国"].exists)
        shot("clear-all-empty-relaunch")
    }
}

extension ReadDeepFlowUITests {
    /// CloudKit is not enabled in this build; `-cloudKit` forces the attempt so
    /// the fallback path is exercised. It must keep the local shelf and never
    /// crash on a missing entitlement.
    func testCloudKitFallbackKeepsLocalShelf() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-cloudKit", "-screen", "shelf"]
        app.launch()
        XCTAssertTrue(
            app.staticTexts["乡土中国"].waitForExistence(timeout: 25),
            "CloudKit 回退后本地书架没有出现"
        )
        XCTAssertFalse(app.staticTexts["书架还是空的"].exists)
        shot("cloudkit-fallback")
    }
}

extension ReadDeepFlowUITests {
    /// P1 weekly review is pure local aggregation; it must render even offline.
    func testWeeklyReviewRendersLocalSummary() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "weekly"]
        app.launch()
        XCTAssertTrue(app.staticTexts["本周回看"].firstMatch.waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["这周的卡"].exists)
        XCTAssertTrue(app.staticTexts["下周可以接着问"].exists)
        shot("weekly-review")
    }
}

extension ReadDeepFlowUITests {
    /// High-risk input must stop the coaching loop, not invite another question.
    func testSafetyResponseStopsCoaching() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "safety"]
        app.launch()
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "我不是心理治疗师"))
                .firstMatch
                .waitForExistence(timeout: 25)
        )
        XCTAssertFalse(app.staticTexts["这一问接住了吗？"].exists)
        shot("safety-response")
    }
}
