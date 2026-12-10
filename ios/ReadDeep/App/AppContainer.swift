import Foundation
import Observation
import SwiftUI
import UIKit

// MARK: - Routes

enum AppRoute: Hashable {
    case book(UUID)
    case card(UUID)
}

enum ScreenshotScreen: String {
    case onboarding
    case shelf
    case session
    case card
    case settings
    // Extra states used to verify real flows (same views as the tappable app).
    case bookDetail
    case addBook
    case readingLimit
    case archive
    case cardDetail
    case onboardingByok
    case sessionStream
    case cardConfirm
    case cardEdit
}

enum ScreenshotMode {
    static func current(arguments: [String] = ProcessInfo.processInfo.arguments) -> ScreenshotScreen? {
        guard let index = arguments.firstIndex(of: "-screen"),
              arguments.index(after: index) < arguments.endIndex else { return nil }
        return ScreenshotScreen(rawValue: arguments[arguments.index(after: index)])
    }
}

// MARK: - Add result

enum AddBookOutcome: Equatable {
    case added
    case alreadyOnShelf
    case readingLimitReached
    case failed(String)

    var isSuccess: Bool {
        switch self {
        case .added, .alreadyOnShelf: true
        default: false
        }
    }
}

/// Where the BYOK key currently lives. `keychain` is the only state that lets
/// the app build a real network client; `memoryOnly` is the fallback when the
/// Keychain refuses the write (stub build, locked device, entitlements).
enum KeyStatus: Equatable {
    case missing
    case keychain
    case memoryOnly

    var label: String {
        switch self {
        case .missing: "还没配置"
        case .keychain: "已保存（Keychain）"
        case .memoryOnly: "仅本次运行有效（内存）"
        }
    }

    var isSaved: Bool { self != .missing }
}

// MARK: - Container

/// Single injection point for the App: Core protocols, demo repository
/// implementations, and the small amount of session/UI state the demo needs.
@MainActor
@Observable
final class AppContainer {
    // Core protocols (injected; a future merge swaps in the real Core actors)
    let shelf: any ShelfRepository
    let sessions: any SessionRepository
    let cards: any CardRepository
    let coachNotes: any CoachNoteRepository
    let keyStore: any APIKeyStoring
    let catalog: DemoCatalog

    /// Question bank of coach-v1 (110 moves), loaded once from the Core assets.
    let moveLibrary: CoachMoveLibrary
    let stageMachine: StageMachine
    let contextBuilder: ContextBuilder

    // Concrete demo handles for demo-only helpers (progress, review records)
    private let shelfStore: DemoShelfRepository
    private let sessionStore: DemoSessionRepository
    private let cardStore: DemoCardRepository
    private let noteStore: DemoCoachNoteRepository

    // MARK: Cached snapshots

    private(set) var entries: [ShelfEntrySnapshot] = []
    private(set) var confirmedCards: [CardSnapshot] = []
    private(set) var drafts: [CardSnapshot] = []
    private(set) var notes: [CoachNoteSnapshot] = []
    private(set) var cardMeta: [UUID: DemoCardMeta] = [:]
    private(set) var versionsByCard: [UUID: [CardVersionSnapshot]] = [:]
    private(set) var exportURL: URL?

    // MARK: Chrome state

    var tab: AppTab = .read
    var readPath: [AppRoute] = []
    var archivePath: [AppRoute] = []
    var toast: ToastMessage?
    var didOnboard = false
    var onboardingStep = 0
    var archiveFilterBookID: UUID?
    var showAddBook = false
    var addBookPreview: BookSnapshot?
    var addBookAutoStatus: ShelfStatus?

    // MARK: Settings (Key: Keychain with an in-memory fallback)

    var selectedProviderID: String = LLMProviderPresets.all.first?.id ?? "agnes"
    var modelName: String = LLMProviderPresets.all.first?.defaultModel ?? "agnes-3.0-flash"
    private(set) var apiKey: String = ""
    private(set) var keyStatus: KeyStatus = .missing
    var preferencesEnabled = true

    // MARK: Session state

    private(set) var activeSession: ActiveSession?
    private(set) var sessionTurns: [TurnSnapshot] = []
    private(set) var sessionStage: ReadingStage = .retell
    private(set) var isThinking = false
    private(set) var streamingText = ""
    private(set) var lastFeedback: SessionFeedback?
    private(set) var goalSkipped = false
    var presentedDraft: DraftBundle?

    // MARK: Lifecycle state

    private(set) var didSeed = false
    let screenshot: ScreenshotScreen?
    private var toastTask: Task<Void, Never>?

    init(screenshot: ScreenshotScreen?) {
        let shelf = DemoShelfRepository()
        let sessions = DemoSessionRepository()
        let cards = DemoCardRepository()
        let notes = DemoCoachNoteRepository()

        self.shelfStore = shelf
        self.sessionStore = sessions
        self.cardStore = cards
        self.noteStore = notes
        self.shelf = shelf
        self.sessions = sessions
        self.cards = cards
        self.coachNotes = notes
        self.keyStore = KeychainAPIKeyStore(service: Self.keychainService)
        self.moveLibrary = CoachMoveLibrary.builtIn()
        self.stageMachine = StageMachine()
        self.contextBuilder = ContextBuilder()
        self.catalog = DemoCatalog.bundled()
        self.screenshot = screenshot
    }

    /// Dev namespace: a development key must never mix with a released one.
    static let keychainService = "com.readdeep.llm.dev"

    /// Non-secret placeholder used only by the `-screen settings` route so the
    /// screenshot shows the post-save key state. Not a credential.
    static let screenshotKeyPlaceholder = "demo-key-not-a-credential-0004"

    /// Reproduces the "saved, Keychain unavailable" state without writing
    /// anything anywhere. The displayed row is the same one `saveKey` produces
    /// when `KeychainAPIKeyStore` refuses the write.
    private func prepareSettingsScreenshot() {
        apiKey = Self.screenshotKeyPlaceholder
        keyStatus = .memoryOnly
        toastTask?.cancel()
        toast = nil
    }

    // MARK: Coach wiring (Demo ⇄ BYOK)

    /// The coach the session actually talks to.
    ///
    /// - Keychain-backed key → BYOK path: `OpenAICompatibleClient` over
    ///   `URLSessionTransport`. That client is still a backend stub in this
    ///   branch, so this branch only becomes reachable once backend lands it.
    /// - Otherwise → `DemoCoachClient`, which still drives the real
    ///   `CoachService` (real prompt, real guardrails, real JSON parse, real
    ///   fallback) with zero network traffic.
    var coach: any CoachResponding {
        if keyStatus == .keychain, !apiKey.isEmpty {
            return CoachService(
                llm: OpenAICompatibleClient(
                    baseURL: currentProvider.baseURL,
                    apiKey: apiKey,
                    transport: URLSessionTransport()
                ),
                model: modelName
            )
        }
        return CoachService(llm: DemoCoachClient(), model: modelName)
    }

    // MARK: Boot

    func bootstrap() async {
        guard !didSeed else { return }
        didSeed = true
        loadStoredKey()
        if !ProcessInfo.processInfo.arguments.contains("-empty") {
            await seedDemoData()
        }
        await refreshAll()
        await prepareScreenshot()
    }

    /// Reads the key that belongs to the selected provider from the Keychain.
    /// A refusal (stub build, locked device) just leaves the app in demo mode.
    private func loadStoredKey() {
        do {
            let stored = try keyStore.key(for: currentProvider.id) ?? ""
            apiKey = stored
            keyStatus = stored.isEmpty ? .missing : .keychain
        } catch {
            apiKey = ""
            keyStatus = .missing
        }
    }

    private func seedDemoData() async {
        for seed in DemoSeed.shelfEntries(catalog: catalog) {
            if let entry = try? await shelfStore.add(seed.book, status: seed.status) {
                await shelfStore.setProgress(entryID: entry.id, chapter: seed.progress)
            }
        }

        for seed in DemoSeed.confirmedCards(catalog: catalog) {
            try? await cards.saveDraft(seed.card, sourceTurnIDs: [])
            _ = try? await cards.confirmDraft(cardID: seed.card.id)
            cardMeta[seed.card.id] = seed.meta
        }

        let draft = DemoSeed.pendingDraft(catalog: catalog)
        try? await cards.saveDraft(draft.card, sourceTurnIDs: [])
        cardMeta[draft.card.id] = draft.meta

        for note in DemoSeed.notes() {
            try? await coachNotes.save(note)
        }
    }

    private func prepareScreenshot() async {
        guard let screenshot else { return }
        switch screenshot {
        case .onboarding:
            tab = .read
        case .onboardingByok:
            tab = .read
            onboardingStep = 2
        case .shelf:
            tab = .read
        case .settings:
            tab = .settings
            prepareSettingsScreenshot()
        case .card:
            tab = .read
            presentedDraft = DemoSeed.cardShowcase(catalog: catalog)
        case .session:
            tab = .read
            await prepareSessionScreenshot()
        case .bookDetail:
            tab = .read
            if let book = catalog.book(titled: "乡土中国") {
                readPath = [.book(book.id)]
            }
        case .addBook:
            tab = .read
            addBookPreview = catalog.book(titled: "人类简史")
            addBookAutoStatus = nil
            showAddBook = true
        case .readingLimit:
            tab = .read
            addBookPreview = catalog.book(titled: "人类简史")
            addBookAutoStatus = .reading
            showAddBook = true
        case .archive:
            tab = .archive
        case .cardDetail:
            tab = .archive
            if let card = confirmedCards.first {
                archivePath = [.card(card.id)]
            }
        case .sessionStream:
            tab = .read
            await prepareSessionScreenshot()
            await sendTurn("我表哥那次借钱，其实让我有点不舒服。")
        case .cardConfirm:
            await confirmShowcase()
            tab = .archive
        case .cardEdit:
            await confirmShowcase()
            let target = DemoSeed.cardShowcase(catalog: catalog)
            var edited = target.card
            edited.judgment = "关系是一圈圈推出去的波纹，不是一张固定的网。"
            _ = await editCard(cardID: edited.id, content: edited)
            tab = .archive
            archivePath = [.card(edited.id)]
        }
    }

    private func confirmShowcase() async {
        let bundle = DemoSeed.cardShowcase(catalog: catalog)
        try? await cards.saveDraft(bundle.card, sourceTurnIDs: [])
        cardMeta[bundle.card.id] = bundle.meta
        presentedDraft = bundle
        _ = await confirmDraft(bundle.card)
    }

    private func prepareSessionScreenshot() async {
        guard let book = catalog.book(titled: "乡土中国") ?? entries.first?.book else { return }
        let goal = "弄明白「差序格局」到底在说什么。"
        let profile = Self.coachProfile(for: book)
        guard let created = try? await sessions.createSession(bookID: book.id, goal: goal, profile: profile) else {
            return
        }
        let turns = DemoSeed.sessionTurns()
        for turn in turns {
            try? await sessions.append(turn, to: created.id)
        }
        if let lastStage = turns.last(where: { $0.role == .assistant })?.stage {
            try? await sessions.advanceStage(lastStage, for: created.id)
        }
        let snapshot = (try? await sessions.session(id: created.id)) ?? created
        activeSession = ActiveSession(snapshot: snapshot, book: book, goal: goal)
        sessionTurns = turns
        sessionStage = turns.last(where: { $0.stage != nil })?.stage ?? .challenge
    }

    // MARK: Refresh

    func refreshAll() async {
        entries = (try? await shelf.entries()) ?? []
        confirmedCards = (try? await cards.cards(bookID: nil)) ?? []
        drafts = (try? await cards.drafts()) ?? []
        notes = (try? await coachNotes.notes()) ?? []
        writeExportFile()
    }

    private func writeExportFile() {
        let markdown = renderExportMarkdown()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("读透-导出.md")
        do {
            try markdown.write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
        } catch {
            exportURL = nil
        }
    }

    // MARK: Lookup

    var readingEntries: [ShelfEntrySnapshot] {
        entries
            .filter { $0.status == .reading }
            .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
    }

    func entries(with status: ShelfStatus) -> [ShelfEntrySnapshot] {
        entries
            .filter { $0.status == status }
            .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
    }

    func entry(forBookID bookID: UUID) -> ShelfEntrySnapshot? {
        entries.first { $0.book.id == bookID }
    }

    func book(forID id: UUID) -> BookSnapshot? {
        entry(forBookID: id)?.book ?? catalog.book(id: id)
    }

    var currentProvider: LLMProvider {
        LLMProviderPresets.all.first { $0.id == selectedProviderID } ?? LLMProviderPresets.all[0]
    }

    /// Only the last four characters ever reach the screen (or a screenshot).
    var maskedKey: String {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "未配置" }
        return "•••••••• \(trimmed.suffix(4))"
    }

    var enabledNotes: [CoachNoteSnapshot] {
        notes.filter(\.enabled)
    }

    func meta(for cardID: UUID) -> DemoCardMeta {
        cardMeta[cardID] ?? DemoCardMeta(
            bookID: nil,
            bookTitle: "",
            chapterTitle: "",
            createdAt: .now,
            sources: [:],
            stance: nil,
            reviewNote: nil,
            lastReviewedAt: nil
        )
    }

    func cards(forBookID bookID: UUID?) -> [CardSnapshot] {
        guard let bookID else { return confirmedCards }
        return confirmedCards.filter { meta(for: $0.id).bookID == bookID }
    }

    var booksOnShelf: [BookSnapshot] {
        entries.map(\.book)
    }

    // MARK: Shelf actions

    @discardableResult
    func addBook(_ book: BookSnapshot, status: ShelfStatus) async -> AddBookOutcome {
        let alreadyOnShelf = entry(forBookID: book.id) != nil
        if status == .reading,
           entry(forBookID: book.id)?.status != .reading,
           readingEntries.count >= 2 {
            return .readingLimitReached
        }
        do {
            let entry = try await shelfStore.add(book, status: .wantToRead)
            if status != .wantToRead {
                do {
                    try await shelf.setStatus(entryID: entry.id, status: status)
                } catch ShelfError.activeReadingLimitReached {
                    await refreshAll()
                    return .readingLimitReached
                }
            }
            await refreshAll()
            showToast(status == .reading ? "《\(book.title)》放进在读" : "《\(book.title)》已加入书架")
            return alreadyOnShelf ? .alreadyOnShelf : .added
        } catch {
            return .failed("没能加入书架，请再试一次。")
        }
    }

    func makeRoom(_ entry: ShelfEntrySnapshot) async -> Bool {
        do {
            try await shelf.setStatus(entryID: entry.id, status: .wantToRead)
            await refreshAll()
            showToast("《\(entry.book.title)》移到想读")
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func setStatus(_ entry: ShelfEntrySnapshot, to status: ShelfStatus) async -> ShelfError? {
        do {
            try await shelf.setStatus(entryID: entry.id, status: status)
            await refreshAll()
            return nil
        } catch let error as ShelfError {
            return error
        } catch {
            return .entryNotFound(entry.id)
        }
    }

    func removeFromShelf(_ entry: ShelfEntrySnapshot) async {
        try? await shelf.remove(entryID: entry.id)
        await refreshAll()
        showToast("《\(entry.book.title)》移出书架，思考卡还在")
    }

    func advanceChapter(_ shelfEntry: ShelfEntrySnapshot) async {
        _ = try? await shelfStore.advanceProgress(entryID: shelfEntry.id)
        await refreshAll()
        let current = entry(forBookID: shelfEntry.book.id)?.progressChapter ?? shelfEntry.progressChapter
        let chapter = DemoChapters.title(for: shelfEntry.book, chapterIndex: current)
        showToast("读到第 \(current + 1) 章 · \(chapter)")
    }

    func markFinished(_ shelfEntry: ShelfEntrySnapshot) async {
        _ = try? await shelfStore.markFinished(entryID: shelfEntry.id)
        await refreshAll()
        showToast("《\(shelfEntry.book.title)》标为读完")
    }

    func openBook(_ bookID: UUID) {
        tab = .read
        if readPath.last != .book(bookID) {
            readPath.append(.book(bookID))
        }
    }

    // MARK: Session actions

    /// The coach only needs the genre: the move bank's `subgenre` tags are
    /// English method tags (fiction/poetry/drama/any) while the catalog uses
    /// Chinese genre labels, so passing one filters out every move of that
    /// genre (literature + 当代小说 → 0 candidates).
    static func coachProfile(for book: BookSnapshot) -> ProfileContext {
        ProfileContext(genre: book.genre)
    }

    func startSession(book: BookSnapshot) async {
        let profile = Self.coachProfile(for: book)
        guard let created = try? await sessions.createSession(bookID: book.id, goal: nil, profile: profile) else {
            showToast("这次没开起来，请再试一次。")
            return
        }
        let opening = TurnSnapshot(
            role: .assistant,
            content: "这次读到什么，让你想停下来？",
            stage: .retell
        )
        try? await sessions.append(opening, to: created.id)
        activeSession = ActiveSession(snapshot: created, book: book, goal: "")
        sessionTurns = [opening]
        sessionStage = .retell
        streamingText = ""
        isThinking = false
        lastFeedback = nil
        goalSkipped = false
    }

    func setGoal(_ text: String) async {
        guard let active = activeSession else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeSession?.goal = trimmed
        await sessionStore.setGoal(trimmed, for: active.id)
    }

    func skipGoal() {
        goalSkipped = true
    }

    func sendTurn(_ text: String) async {
        guard let active = activeSession, !isThinking else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let userTurn = TurnSnapshot(role: .user, content: trimmed)
        try? await sessions.append(userTurn, to: active.id)
        sessionTurns = (try? await sessions.turns(in: active.id)) ?? sessionTurns + [userTurn]
        lastFeedback = nil
        isThinking = true
        streamingText = ""

        let context = buildContext(active: active, turns: sessionTurns)
        let plan = candidatePlan(for: context.profile, from: context.stage)

        do {
            guard !plan.moves.isEmpty else {
                throw CoreError.invalidContext("no candidates for \(context.profile.genre.rawValue)")
            }
            let result = try await coach.respond(context: context, candidates: plan.moves)
            await reveal(result)
            await completeCoachTurn(result, active: active)
        } catch {
            showToast(Self.message(for: error))
        }

        isThinking = false
        streamingText = ""
    }

    /// Candidates for the stage the coach should move the reader to.
    ///
    /// `context.stage` stays the *current* stage (prompt + guardrails read it);
    /// only the candidate moves come from a stage 1–2 steps ahead, which is
    /// exactly what `StageMachine.canTransition` allows and what makes the
    /// capsule advance. The bank is sparse, so empty stages are skipped
    /// (`practical`/`science` have no `clarify` moves, `mathematics` no
    /// `challenge`).
    private func candidatePlan(
        for profile: ProfileContext,
        from current: ReadingStage
    ) -> (stage: ReadingStage, moves: [CoachMove]) {
        let forward = [1, 2].compactMap { delta in
            ReadingStage.allCases.first { $0.order == current.order + delta }
        }
        for stage in forward {
            let moves = moveLibrary.candidates(for: profile, stage: stage, limit: 5)
            if !moves.isEmpty { return (stage, moves) }
        }
        let here = moveLibrary.candidates(for: profile, stage: current, limit: 5)
        if !here.isEmpty { return (current, here) }
        let wrapUp = moveLibrary.candidates(for: profile, stage: .internalize, limit: 5)
        return wrapUp.isEmpty ? (current, []) : (.internalize, wrapUp)
    }

    /// Types the coach's words out character by character. The content is
    /// `CoachTurnResult` and nothing else; only the timing is cosmetic.
    private func reveal(_ result: CoachTurnResult) async {
        let text = Self.displayText(result.output)
        guard !text.isEmpty else { return }
        if UIAccessibility.isReduceMotionEnabled {
            streamingText = text
            try? await Task.sleep(for: .milliseconds(160))
            return
        }
        var revealed = ""
        var index = text.startIndex
        while index < text.endIndex {
            let end = text.index(index, offsetBy: 2, limitedBy: text.endIndex) ?? text.endIndex
            revealed += String(text[index..<end])
            streamingText = revealed
            index = end
            try? await Task.sleep(for: .milliseconds(12))
        }
        try? await Task.sleep(for: .milliseconds(80))
    }

    static func displayText(_ output: CoachOutput) -> String {
        [output.acknowledgment, output.question]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    private func completeCoachTurn(_ result: CoachTurnResult, active: ActiveSession) async {
        // The reader may have ended or left the session while the coach was
        // replying; never resurrect a closed transcript.
        guard activeSession?.id == active.id else { return }
        let output = result.output
        let nextStage = stageMachine.resolve(current: sessionStage, proposed: output.stage)
        let turn = TurnSnapshot(
            role: .assistant,
            content: Self.displayText(output),
            stage: nextStage
        )
        try? await sessions.append(turn, to: active.id)
        try? await sessions.advanceStage(nextStage, for: active.id)
        sessionTurns = (try? await sessions.turns(in: active.id)) ?? sessionTurns + [turn]
        sessionStage = nextStage
        if var snapshot = activeSession?.snapshot {
            snapshot.stage = nextStage
            snapshot.turnCount = sessionTurns.count
            activeSession?.snapshot = snapshot
        }
        if result.usedSafeFallback {
            showToast("模型这次没按格式回，我先用最简单的问法接住你。")
        }
    }

    private func buildContext(active: ActiveSession, turns: [TurnSnapshot]) -> CoachContext {
        contextBuilder.build(
            goal: active.goal.isEmpty ? nil : active.goal,
            profile: active.profile,
            stage: sessionStage,
            turns: turns,
            cards: confirmedCards,
            notes: preferencesEnabled ? notes : []
        )
    }

    /// Turns a coach failure into a next step instead of a stack trace. The
    /// reader never sees provider jargon.
    private static func message(for error: Error) -> String {
        if let core = error as? CoreError {
            switch core {
            case .invalidContext:
                return "这一步暂时没有合适的问法，换个说法或者说「先停一下」。"
            case .notImplemented:
                return "这个能力还没接上（演示模式），可以先换个说法继续。"
            case .decodingFailed, .limitReached:
                return "这一次没接上，再发一次就好。"
            }
        }
        if let llm = error as? LLMError {
            switch llm {
            case .unauthorized:
                return "Key 没通过校验，去设置里换一个。"
            case .insufficientBalance:
                return "账户余额不够了，先换个 Key。"
            case .rateLimited:
                return "请求太密了，等几秒再发。"
            case .timeout:
                return "等太久了，网络可能不稳。再发一次。"
            case .network:
                return "网络没接上，检查一下代理。"
            case .cancelled:
                return "这次发送取消了。"
            case .invalidResponse, .server:
                return "模型回的内容对不上，再发一次。"
            }
        }
        return "这一次没接上，再发一次就好。"
    }

    func recordFeedback(_ feedback: SessionFeedback) {
        lastFeedback = feedback
        switch feedback {
        case .helped:
            showToast("记下了：这一问接住了")
        case .missed:
            showToast("记下了：这一问没接住")
        case .lecture:
            showToast("记下了：太像讲课")
        case .skip:
            showToast("跳过了这次反馈")
        }
    }

    func endSession() async {
        guard let active = activeSession else { return }
        try? await sessions.finish(sessionID: active.id)
        let bundle = DemoDraftBuilder.make(book: active.book, goal: active.goal, turns: sessionTurns)
        let sourceTurnIDs = sessionTurns.filter { $0.role == .user }.map(\.id)
        try? await cards.saveDraft(bundle.card, sourceTurnIDs: sourceTurnIDs)
        cardMeta[bundle.card.id] = bundle.meta
        activeSession = nil
        sessionTurns = []
        presentedDraft = bundle
        await refreshAll()
    }

    func abandonSession() {
        activeSession = nil
        sessionTurns = []
        isThinking = false
        streamingText = ""
    }

    // MARK: Card actions

    func deferDraft(_ card: CardSnapshot) async {
        let meta = draftMeta(for: card)
        try? await cards.saveDraft(card, sourceTurnIDs: [])
        cardMeta[card.id] = meta
        presentedDraft = nil
        await refreshAll()
        showToast("草稿留在档案里，不会丢")
    }

    func confirmDraft(_ card: CardSnapshot) async -> Bool {
        let meta = draftMeta(for: card)
        let sourceTurnIDs = sessionTurns.filter { $0.role == .user }.map(\.id)
        try? await cards.saveDraft(card, sourceTurnIDs: sourceTurnIDs)
        do {
            _ = try await cards.confirmDraft(cardID: card.id)
            cardMeta[card.id] = meta
            presentedDraft = nil
            tab = .archive
            archivePath = []
            await refreshAll()
            showToast("已入档 · 第 \(card.version) 版")
            return true
        } catch {
            showToast("没能入档，请再试一次。")
            return false
        }
    }

    private func draftMeta(for card: CardSnapshot) -> DemoCardMeta {
        if let existing = cardMeta[card.id] {
            return existing
        }
        if let bundle = presentedDraft, bundle.card.id == card.id {
            return bundle.meta
        }
        return DemoCardMeta(
            bookID: nil,
            bookTitle: "未关联的书",
            chapterTitle: "",
            createdAt: .now,
            sources: [:],
            stance: nil,
            reviewNote: nil,
            lastReviewedAt: nil
        )
    }

    func loadVersions(for cardID: UUID) async {
        versionsByCard[cardID] = (try? await cards.versions(of: cardID)) ?? []
    }

    @discardableResult
    func editCard(cardID: UUID, content: CardSnapshot) async -> CardSnapshot? {
        do {
            let updated = try await cards.editCard(cardID: cardID, with: content, deviceID: "demo-device")
            var meta = meta(for: cardID)
            meta.sources = Dictionary(uniqueKeysWithValues: CardFieldKey.allCases.map { ($0, .edited) })
            cardMeta[cardID] = meta
            await refreshAll()
            await loadVersions(for: cardID)
            showToast("已保存为第 \(updated.version) 版")
            return updated
        } catch {
            showToast("没能保存，请再试一次。")
            return nil
        }
    }

    func review(cardID: UUID, stance: ReviewStance, note: String?) async {
        await loadVersions(for: cardID)
        guard let version = versionsByCard[cardID]?.last else { return }
        try? await cards.review(cardID: cardID, versionID: version.id, stance: stance, note: note)
        var meta = meta(for: cardID)
        meta.stance = stance
        meta.reviewNote = note
        meta.lastReviewedAt = .now
        cardMeta[cardID] = meta
        await refreshAll()
    }

    // MARK: Notes

    func toggleNote(_ note: CoachNoteSnapshot) async {
        var updated = note
        updated.enabled.toggle()
        try? await coachNotes.save(updated)
        await refreshAll()
    }

    func deleteNote(_ note: CoachNoteSnapshot) async {
        try? await coachNotes.remove(id: note.id)
        await refreshAll()
        showToast("这条偏好已删掉")
    }

    func addSampleNote() async {
        guard notes.count < 5 else {
            showToast("偏好最多 5 条")
            return
        }
        let note = CoachNoteSnapshot(text: "你更喜欢先讲具体的例子，再回到概念。", enabled: false)
        try? await coachNotes.save(note)
        await refreshAll()
        showToast("已加一条，默认关闭")
    }

    // MARK: Settings

    func selectProvider(_ provider: LLMProvider) {
        selectedProviderID = provider.id
        modelName = provider.defaultModel
        loadStoredKey()
    }

    /// Saves through `KeychainAPIKeyStore`. A Keychain refusal never blocks the
    /// reader: the key stays in memory for this run and the UI says so. Only a
    /// Keychain-backed key switches the coach to the real BYOK client.
    func saveKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearKey()
            return
        }
        apiKey = trimmed
        do {
            try keyStore.save(trimmed, for: currentProvider.id)
            keyStatus = .keychain
            showToast("Key 已保存（Keychain）")
        } catch {
            keyStatus = .memoryOnly
            showToast("Keychain 现在不可用：Key 仅本次运行有效")
        }
    }

    func clearKey() {
        apiKey = ""
        keyStatus = .missing
        try? keyStore.removeKey(for: currentProvider.id)
        showToast("Key 已清空")
    }

    func clearAllData() async {
        await shelfStore.removeAll()
        await sessionStore.removeAll()
        await cardStore.removeAll()
        await noteStore.removeAll()
        activeSession = nil
        presentedDraft = nil
        cardMeta = [:]
        versionsByCard = [:]
        sessionTurns = []
        readPath = []
        archivePath = []
        await refreshAll()
        showToast("演示数据已清空")
    }

    // MARK: Toast

    func showToast(_ text: String, undoTitle: String? = nil) {
        toastTask?.cancel()
        withAnimation(RDMotion.fade) {
            toast = ToastMessage(text: text, undoTitle: undoTitle)
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(RDMotion.fade) { self?.toast = nil }
            }
        }
    }

    // MARK: Export

    func renderExportMarkdown() -> String {
        var lines: [String] = []
        lines.append("# 读透 · 思考卡导出")
        lines.append("")
        lines.append("导出时间：\(RDDate.short(.now))")
        lines.append("")

        lines.append("## 已确认 · \(confirmedCards.count) 张")
        lines.append("")
        if confirmedCards.isEmpty {
            lines.append("还没有确认入档的思考卡。")
            lines.append("")
        }
        for card in confirmedCards {
            let meta = meta(for: card.id)
            lines.append("### \(card.displayTitle)")
            lines.append("")
            lines.append("- 书：\(meta.bookTitle.isEmpty ? "未关联" : meta.bookTitle)")
            if !meta.chapterTitle.isEmpty { lines.append("- 章节：\(meta.chapterTitle)") }
            lines.append("- 版本：第 \(card.version) 版")
            for key in CardFieldKey.allCases {
                let value = card.value(for: key).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { continue }
                lines.append("")
                lines.append("**\(key.label)**（\(meta.sources[key]?.rawValue ?? "你的原话")）")
                lines.append("")
                lines.append(value)
            }
            if let stance = meta.stance {
                lines.append("")
                lines.append("- 现在怎么看：\(stance.displayName)")
            }
            lines.append("")
            lines.append("---")
            lines.append("")
        }

        if !drafts.isEmpty {
            lines.append("## 未入档草稿 · \(drafts.count) 张")
            lines.append("")
            for draft in drafts {
                let meta = meta(for: draft.id)
                lines.append("- \(draft.displayTitle)（\(meta.bookTitle.isEmpty ? "未关联" : meta.bookTitle)）")
            }
            lines.append("")
        }

        if !notes.isEmpty {
            lines.append("## 陪读偏好")
            lines.append("")
            for note in notes {
                lines.append("- \(note.enabled ? "开启" : "关闭")：\(note.text)")
            }
            lines.append("")
        }

        lines.append("> 这份导出只包含你自己写下的文字。AI 只整理，没有改你的意思。")
        return lines.joined(separator: "\n")
    }
}
