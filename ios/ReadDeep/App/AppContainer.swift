import Foundation
import Observation
import SwiftUI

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

enum KeyStatus: Equatable {
    case missing
    case saved

    var label: String {
        switch self {
        case .missing: "还没配置"
        case .saved: "已保存在演示内存"
        }
    }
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
    let coach: any CoachResponding
    let catalog: DemoCatalog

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

    // MARK: Settings (in-memory demo)

    var selectedProviderID: String = LLMProviderPresets.all.first?.id ?? "agnes"
    var modelName: String = LLMProviderPresets.all.first?.defaultModel ?? "agnes-3.0-flash"
    var apiKey: String = ""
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
        self.coach = DemoCoachService()
        self.catalog = DemoCatalog.bundled()
        self.screenshot = screenshot
    }

    // MARK: Boot

    func bootstrap() async {
        guard !didSeed else { return }
        didSeed = true
        if !ProcessInfo.processInfo.arguments.contains("-empty") {
            await seedDemoData()
        }
        await refreshAll()
        await prepareScreenshot()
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
        let profile = ProfileContext(genre: book.genre, subgenre: book.subgenre)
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

    var keyStatus: KeyStatus {
        apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .missing : .saved
    }

    var maskedKey: String {
        guard !apiKey.isEmpty else { return "未配置" }
        let tail = apiKey.suffix(4)
        return "sk-••••••••\(tail)"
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

    func startSession(book: BookSnapshot) async {
        let profile = ProfileContext(genre: book.genre, subgenre: book.subgenre)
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
        let candidates = DemoMoveLibrary().candidates(for: context.profile, stage: context.stage)

        if let streaming = coach as? any StreamingCoach {
            do {
                for try await event in streaming.stream(context: context, candidates: candidates) {
                    switch event {
                    case .progress(let raw):
                        streamingText = Self.previewText(from: raw)
                    case .finished(let result):
                        await completeCoachTurn(result, active: active)
                    }
                }
            } catch {
                await completeCoachTurn(
                    CoachTurnResult(
                        output: DemoCoachService.fallback(
                            context: context,
                            stage: DemoPacing.next(after: context.stage),
                            moveID: candidates.first?.id ?? "demo.retell.1"
                        ),
                        promptVersion: "coach-v1-demo",
                        candidateMoveIDs: candidates.map(\.id),
                        usedSafeFallback: true
                    ),
                    active: active
                )
            }
        } else if let result = try? await coach.respond(context: context, candidates: candidates) {
            await completeCoachTurn(result, active: active)
        } else {
            showToast("这一次没接上，继续说就好。")
        }

        isThinking = false
        streamingText = ""
    }

    private func completeCoachTurn(_ result: CoachTurnResult, active: ActiveSession) async {
        let output = result.output
        let text = [output.acknowledgment, output.question]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n\n")
        let turn = TurnSnapshot(
            role: .assistant,
            content: text,
            stage: output.stage
        )
        try? await sessions.append(turn, to: active.id)
        try? await sessions.advanceStage(output.stage, for: active.id)
        sessionTurns = (try? await sessions.turns(in: active.id)) ?? sessionTurns + [turn]
        sessionStage = output.stage
        if var snapshot = activeSession?.snapshot {
            snapshot.stage = output.stage
            snapshot.turnCount = sessionTurns.count
            activeSession?.snapshot = snapshot
        }
    }

    private func buildContext(active: ActiveSession, turns: [TurnSnapshot]) -> CoachContext {
        let notesForContext = preferencesEnabled ? Array(notes.filter(\.enabled).prefix(3)) : []
        return CoachContext(
            goal: active.goal.isEmpty ? nil : active.goal,
            profile: active.profile,
            stage: sessionStage,
            recentTurns: Array(turns.suffix(6)),
            authorizedCards: Array(confirmedCards.prefix(3)),
            coachNotes: notesForContext
        )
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
    }

    func saveKey(_ key: String) {
        apiKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        showToast(apiKey.isEmpty ? "Key 已清空" : "Key 记在演示内存里，重启会清空")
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

    // MARK: Streaming preview

    /// Pulls readable text out of a partially-streamed JSON object so the
    /// session can type the coach's words instead of raw JSON.
    static func previewText(from raw: String) -> String {
        let acknowledgment = partialString("acknowledgment", in: raw)
        let question = partialString("question", in: raw)
        var parts: [String] = []
        if !acknowledgment.isEmpty { parts.append(acknowledgment) }
        if !question.isEmpty { parts.append(question) }
        return parts.joined(separator: "\n\n")
    }

    private static func partialString(_ key: String, in raw: String) -> String {
        guard let keyRange = raw.range(of: "\"\(key)\"") else { return "" }
        guard let colon = raw[keyRange.upperBound...].firstIndex(of: ":") else { return "" }
        guard let opening = raw[colon...].firstIndex(of: "\"") else { return "" }
        var result = ""
        var escaped = false
        var index = raw.index(after: opening)
        while index < raw.endIndex {
            let character = raw[index]
            if escaped {
                switch character {
                case "n": result.append("\n")
                case "t": result.append("\t")
                default: result.append(character)
                }
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "\"" {
                break
            } else {
                result.append(character)
            }
            index = raw.index(after: index)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
