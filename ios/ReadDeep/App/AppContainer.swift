import Foundation
import Observation
import SwiftUI
import UIKit

// MARK: - Routes

enum AppRoute: Hashable {
    case book(UUID)
    case card(UUID)
    case weekly
    case trash
    case readerCases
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
    // Voice capture (SPEC v0.4). Same views as the app; the recogniser is faked.
    case voice
    case voiceReview
    case weekly
    case safety
    case scope
    case memory
    case trash
    case chapters
    case readerCases
    case comparison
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

// MARK: - Persisted settings

/// The few values that must survive a cold launch: onboarding completion and
/// the BYOK provider/model/preferences choice.
///
/// A value type over `UserDefaults` so every key lives in one place and a test
/// can build one over a throwaway suite. `AppContainer` reads it in `init`
/// (before the first frame) and writes it from the property observers, i.e.
/// only after a reader actually changes a setting.
struct AppSettings {
    static let onboardingCompletedKey = "readdeep.onboarding.completed"
    static let selectedProviderIDKey = "readdeep.llm.provider"
    static let modelNameKey = "readdeep.llm.model"
    static let preferencesEnabledKey = "readdeep.preferences.enabled"
    static let memoryDisabledCardIDsKey = "readdeep.memory.disabledCards"
    static let dismissedPreferenceIDsKey = "readdeep.preference.dismissed"
    static let readerCasesEnabledKey = "readdeep.readerCases.enabled"
    /// Set by "delete all data": the demo seed must never come back after the
    /// reader explicitly cleared it.
    static let demoDataClearedKey = "readdeep.demo.cleared"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var onboardingCompleted: Bool {
        defaults.bool(forKey: Self.onboardingCompletedKey)
    }

    func setOnboardingCompleted(_ completed: Bool) {
        defaults.set(completed, forKey: Self.onboardingCompletedKey)
    }

    var selectedProviderID: String? {
        Self.cleaned(defaults.string(forKey: Self.selectedProviderIDKey))
    }

    func setSelectedProviderID(_ providerID: String) {
        defaults.set(providerID, forKey: Self.selectedProviderIDKey)
    }

    var modelName: String? {
        Self.cleaned(defaults.string(forKey: Self.modelNameKey))
    }

    func setModelName(_ modelName: String) {
        defaults.set(modelName, forKey: Self.modelNameKey)
    }

    /// `nil` when the reader never touched the toggle, so the default stays on.
    var preferencesEnabled: Bool? {
        defaults.object(forKey: Self.preferencesEnabledKey) as? Bool
    }

    func setPreferencesEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.preferencesEnabledKey)
    }

    /// Cards the reader switched off in "AI 记得什么". Stored as UUID strings
    /// because UserDefaults has no native UUID-array type.
    var memoryDisabledCardIDs: Set<UUID> {
        Set(
            (defaults.stringArray(forKey: Self.memoryDisabledCardIDsKey) ?? [])
                .compactMap(UUID.init(uuidString:))
        )
    }

    func setMemoryDisabledCardIDs(_ ids: Set<UUID>) {
        defaults.set(ids.map(\.uuidString).sorted(), forKey: Self.memoryDisabledCardIDsKey)
    }

    /// Proposal ids the reader declined ("这次不用"). Kept so the same
    /// evidence never asks twice.
    var dismissedPreferenceIDs: Set<String> {
        Set(defaults.stringArray(forKey: Self.dismissedPreferenceIDsKey) ?? [])
    }

    func setDismissedPreferenceIDs(_ ids: Set<String>) {
        defaults.set(ids.sorted(), forKey: Self.dismissedPreferenceIDsKey)
    }

    /// Whether the reader lets their own past cases steer the coach. Default on.
    var readerCasesEnabled: Bool? {
        defaults.object(forKey: Self.readerCasesEnabledKey) as? Bool
    }

    func setReaderCasesEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.readerCasesEnabledKey)
    }

    var demoDataCleared: Bool {
        defaults.bool(forKey: Self.demoDataClearedKey)
    }

    func setDemoDataCleared(_ cleared: Bool) {
        defaults.set(cleared, forKey: Self.demoDataClearedKey)
    }

    private static func cleaned(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty == false) ? trimmed : nil
    }
}

// MARK: - Container

/// Single injection point for the App: Core protocols, the runtime store, and
/// the small amount of session/UI state the reader flow needs.
@MainActor
@Observable
final class AppContainer {
    // Core protocols. Assigned to the demo actors in `init` (SwiftUI builds the
    // container synchronously) and swapped to `ReadDeepStore` by `bootstrap()`.
    private(set) var shelf: any ShelfRepository
    private(set) var sessions: any SessionRepository
    private(set) var cards: any CardRepository
    private(set) var coachNotes: any CoachNoteRepository
    let keyStore: any APIKeyStoring
    let catalog: DemoCatalog

    /// Speech recogniser for the session composer. The real one never touches
    /// the microphone until the reader taps it; the `-screen voice` routes get
    /// a demo that types a fixed transcript instead.
    let speech: any SpeechTranscribing

    /// Question bank of coach-v1 (110 moves), loaded once from the Core assets.
    let moveLibrary: CoachMoveLibrary
    let stageMachine: StageMachine
    let contextBuilder: ContextBuilder

    // MARK: Storage (SPEC v0.3 §4)

    /// Persisted settings (UserDefaults). Restored in `init`; see `AppSettings`.
    private let settings: AppSettings
    /// True only while `init` copies persisted values into the property
    /// wrappers, so a cold launch never rewrites defaults before the app store
    /// is opened.
    @ObservationIgnored private var isRestoringPersistedState = false

    /// What the four protocol handles above actually are.
    private(set) var storeBackend: StoreBackend = .ephemeral(reason: "not opened yet")
    /// Non-nil only in `.demo`: the v0.1 in-memory repositories, kept so the
    /// demo-only helpers stay reachable in the last-resort backend.
    private var demoBackend: DemoBackend?
    /// `Application Support/ReadDeep` once the store opened.
    private(set) var supportDirectory: URL?
    /// `…/readdeep.sqlite` (nil when the store fell back).
    private(set) var databaseURL: URL?
    /// True until the store opened + seeded, so the first frame is a light
    /// placeholder instead of "书架还是空的".
    private(set) var isBooting = true
    // MARK: Cached snapshots

    private(set) var entries: [ShelfEntrySnapshot] = []
    /// Reader-managed chapters, loaded for every shelf book. A missing key
    /// falls back to the catalog defaults; an empty array is intentional.
    private(set) var chapterTitlesByBook: [UUID: [String]] = [:]
    private(set) var confirmedCards: [CardSnapshot] = []
    private(set) var deletedCards: [DeletedCardRecord] = []
    private(set) var drafts: [CardSnapshot] = []
    private(set) var notes: [CoachNoteSnapshot] = []
    private(set) var analytics: any EventLogging = InMemoryAnalytics()
    private(set) var safetyLog: any SafetyEventLogging = InMemorySafetyLog()
    private(set) var feedbackLog: any FeedbackLogging = InMemoryFeedbackLog()
    private(set) var feedbackRecords: [FeedbackRecord] = []
    private(set) var readerCaseLog: any ReaderCaseLogging = InMemoryReaderCaseLog()
    private(set) var readerCases: [ReaderCase] = []
    private(set) var dismissedPreferenceIDs: Set<String> = []
    private(set) var preferenceProposal: PreferenceProposal?
    private(set) var readerCasesEnabled: Bool = true
    /// The move the coach just used; ties feedback to the reader's own case
    /// library and seeds the retriever for the next turn.
    private(set) var lastCoachMoveID: String?
    /// L1 repair directive for the next turn only (set by a negative reaction).
    private(set) var pendingRepair: RepairRequest?
    /// Closing comparison feedback shown right after a session ends.
    private(set) var pendingComparison: SessionComparisonContext?
    private(set) var reviewsByCard: [UUID: [CardReviewRecord]] = [:]
    private(set) var safetySignal: SafetyCategory?
    /// Display-only card metadata (book/chapter/sources/review). Core has no
    /// fields for these, so they live in memory for this run; `card.bookID` is
    /// preferred whenever the store can carry it back.
    private(set) var cardMeta: [UUID: DemoCardMeta] = [:]
    private(set) var versionsByCard: [UUID: [CardVersionSnapshot]] = [:]
    private(set) var exportURL: URL?
    private(set) var exportJSONURL: URL?
    private(set) var diagnosticsURL: URL?
    private let exportService = ExportService()

    private(set) var syncStatus: SyncStatus = .unknown

    // MARK: Chrome state

    var tab: AppTab = .read
    var readPath: [AppRoute] = []
    var archivePath: [AppRoute] = []
    var settingsPath: [AppRoute] = []
    var toast: ToastMessage?
    var didOnboard = false {
        didSet { persistSettings() }
    }
    var onboardingStep = 0
    var archiveFilterBookID: UUID?
    var showAddBook = false
    var addBookPreview: BookSnapshot?
    var addBookAutoStatus: ShelfStatus?

    // MARK: Settings (Key: Keychain with an in-memory fallback)

    var selectedProviderID: String = LLMProviderPresets.all.first?.id ?? "agnes" {
        didSet { persistSettings() }
    }
    var modelName: String = LLMProviderPresets.all.first?.defaultModel ?? "agnes-3.0-flash" {
        didSet { persistSettings() }
    }
    private(set) var apiKey: String = ""
    private(set) var keyStatus: KeyStatus = .missing
    var preferencesEnabled = true {
        didSet { persistSettings() }
    }
    /// Per-card, cross-session consent. A disabled card is filtered before the
    /// context builder ever sees it; the card itself stays in the archive.
    private(set) var memoryDisabledCardIDs: Set<UUID> = []
    /// The cards the active session may send. Starts at the two newest eligible
    /// cards and can be toggled up to three from the "本次发送" sheet.
    private(set) var sessionMemoryCardIDs: Set<UUID> = []

    // MARK: Session state

    private(set) var activeSession: ActiveSession?
    private(set) var sessionHistory: [SessionSnapshot] = []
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
        let settings = AppSettings()
        self.settings = settings
        // Bootstrap happens later; until then the container is wired to the
        // demo actors so every view model has something to talk to.
        let demo = DemoBackend()
        self.demoBackend = demo
        self.shelf = demo.shelf
        self.sessions = demo.sessions
        self.cards = demo.cards
        self.coachNotes = demo.notes
        self.keyStore = KeychainAPIKeyStore(service: Self.keychainService)
        self.moveLibrary = CoachMoveLibrary.builtIn()
        self.stageMachine = StageMachine()
        self.contextBuilder = ContextBuilder()
        self.catalog = DemoCatalog.bundled()
        self.screenshot = screenshot
        // Constructing `AppleSpeechTranscriber` only builds an AVAudioEngine:
        // no authorisation request, no audio session. Launch stays silent.
        switch screenshot {
        case .voice:
            self.speech = DemoSpeechTranscriber(completes: false)
        case .voiceReview:
            self.speech = DemoSpeechTranscriber(completes: true)
        default:
            self.speech = AppleSpeechTranscriber()
        }

        // Restore before the first frame: a launch that already finished
        // onboarding lands on the shelf, and `bootstrap()` then reads the
        // Keychain key for the restored provider instead of the default one.
        // Direct assignments during `init` do fire the observers below (the
        // Observation macro makes these computed), hence the guard.
        isRestoringPersistedState = true
        didOnboard = settings.onboardingCompleted
        if let providerID = settings.selectedProviderID,
           let restored = LLMProviderPresets.all.first(where: { $0.id == providerID }) {
            selectedProviderID = restored.id
        }
        modelName = settings.modelName ?? currentProvider.defaultModel
        preferencesEnabled = settings.preferencesEnabled ?? true
        memoryDisabledCardIDs = settings.memoryDisabledCardIDs
        dismissedPreferenceIDs = settings.dismissedPreferenceIDs
        readerCasesEnabled = settings.readerCasesEnabled ?? true
        isRestoringPersistedState = false

        // QA hook (same family as `-screen`, `-empty`, `-keychainProbe`): force
        // the first-run gate for a deterministic onboarding UI test even when
        // this simulator has already completed it. Never used by the app.
        if ProcessInfo.processInfo.arguments.contains("-resetOnboarding") {
            didOnboard = false
            settings.setOnboardingCompleted(false)
        }
        if ProcessInfo.processInfo.arguments.contains("-resetMemoryConsent") {
            memoryDisabledCardIDs = []
            sessionMemoryCardIDs = []
            settings.setMemoryDisabledCardIDs([])
        }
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
        isBooting = true
        loadStoredKey()
        // QA hook: clear the saved key without touching shelf/cards. Used by the
        // BYOK UI test so a fake key cannot leak into later session tests.
        if ProcessInfo.processInfo.arguments.contains("-clearKey") {
            try? keyStore.removeKey(for: currentProvider.id)
            apiKey = ""
            keyStatus = .missing
        }
        await openStore()
        await analytics.log(.appOpen, props: ["provider": selectedProviderID])
        _ = await analytics.prune(
            olderThan: Date().addingTimeInterval(-RetentionPolicy.default.analyticsRetention)
        )
        _ = await safetyLog.pruneSafety(
            olderThan: Date().addingTimeInterval(-RetentionPolicy.default.safetyRetention)
        )
        await KeychainProbe.runIfRequested()
        if !ProcessInfo.processInfo.arguments.contains("-empty") {
            await seedIfNeeded()
        }
        if ProcessInfo.processInfo.arguments.contains("-clearAll") {
            await clearAllData()
        }
        if ProcessInfo.processInfo.arguments.contains("-seedFeedback") {
            await feedbackLog.logFeedback(
                FeedbackRecord(signal: .helped, model: modelName, coachVersion: "coach-v1", moveID: "prac_problem")
            )
            await feedbackLog.logFeedback(
                FeedbackRecord(signal: .missed, model: modelName, coachVersion: "coach-v1")
            )
        }
        // PRD v0.5.3 §5.4: transcripts expire after 90 days, locally.
        _ = try? await sessions.pruneTurns(
            olderThan: RetentionPolicy.default.turnCutoff(now: .now)
        )
        _ = try? await cards.purgeDeletedCards(
            olderThan: RetentionPolicy.default.deletedCardCutoff(now: .now)
        )
        await refreshAll()
        isBooting = false
        Task { await self.refreshSyncStatus() }
        await prepareScreenshot()
        // QA hook for the reader-case loop: drive one real turn, rate it, then
        // read ZREADERCASE to confirm the app wiring (no network in demo).
        if ProcessInfo.processInfo.arguments.contains("-seedPreference") {
            for minutes in [30.0, 20.0, 10.0] {
                await readerCaseLog.logReaderCase(ReaderCase(
                    profile: .practical,
                    stage: .retell,
                    moveID: "prac_claim",
                    signal: .helped,
                    situation: "我试着用自己的话说清楚。",
                    createdAt: Date().addingTimeInterval(-minutes * 60)
                ))
            }
            await refreshAll()
            if ProcessInfo.processInfo.arguments.contains("-dismissPreference") {
                dismissPreferenceProposal()
            }
            if ProcessInfo.processInfo.arguments.contains("-acceptPreference") {
                await acceptPreferenceProposal()
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-readerCaseProbe"), activeSession != nil {
            await sendTurn("我想试着用自己的话说说差序格局。")
            recordFeedback(.helped)
            try? await Task.sleep(for: .milliseconds(900))
        }
        if ProcessInfo.processInfo.arguments.contains("-comparisonProbe"),
           let comparison = pendingComparison {
            await submitSessionComparison(
                bestID: comparison.turns.first?.id,
                worstID: comparison.turns.last?.id
            )
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    /// Opens the runtime store (SPEC v0.3 §4.1): SQLite on disk, then in-memory
    /// as a fallback, then the demo actors. A degraded boot always toasts, so a
    /// silent step-down is impossible.
    private func openStore() async {
        // Off the main actor: creating the SQLite store must not hold up the
        // first frame (the shelf placeholder is already on screen).
        let handle = await Task.detached(priority: .userInitiated) {
            await AppStoreLoader.open()
        }.value
        shelf = handle.shelf
        sessions = handle.sessions
        cards = handle.cards
        coachNotes = handle.notes
        analytics = handle.analytics
        safetyLog = handle.safety
        feedbackLog = handle.feedback
        readerCaseLog = handle.readerCases
        storeBackend = handle.backend
        supportDirectory = handle.supportDirectory
        databaseURL = handle.databaseURL
        demoBackend = handle.demo
        if let notice = handle.notice ?? handle.backend.notice {
            showToast(notice)
        }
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

    /// Seeds the demo shelf exactly once: the "first run" test is the one SPEC
    /// v0.3 §4.2 names — no shelf entries **and** no cards.
    /// Seeds each domain independently so an interrupted first run (the app
    /// being killed mid-seed) repairs itself on the next launch instead of
    /// locking in a half-seeded store.
    private func seedIfNeeded() async {
        // An explicit "delete all data" wins over the demo seed forever.
        guard !settings.demoDataCleared else { return }
        if let demo = demoBackend {
            await seedDemoData(demo)
            return
        }

        let existingEntries = (try? await shelf.entries()) ?? []
        if existingEntries.isEmpty {
            await seedShelf()
            await seedSession()
        }

        let confirmed = (try? await cards.cards(bookID: nil)) ?? []
        let drafts = (try? await cards.drafts()) ?? []
        if confirmed.isEmpty, drafts.isEmpty {
            await seedCards()
        }

        let notes = (try? await coachNotes.notes()) ?? []
        if notes.isEmpty {
            await seedNotes()
        }
    }

    /// First-run shelf seed for the SQLite store — protocol calls only, no Core
    /// Data access from the App.
    private func seedShelf() async {
        for seed in DemoSeed.shelfEntries(catalog: catalog) {
            guard let entry = try? await shelf.add(seed.book) else { continue }
            if seed.progress > 0 {
                try? await shelf.setProgress(entryID: entry.id, chapter: seed.progress)
            }
            guard seed.status != .wantToRead else { continue }
            do {
                try await shelf.setStatus(entryID: entry.id, status: seed.status)
            } catch {
                showToast("演示书架没能按状态放好，先按想读留着。")
            }
        }
    }

    private func seedSession() async {
        guard let seed = DemoSeed.seedSession(catalog: catalog),
              let created = try? await sessions.createSession(
                  bookID: seed.book.id,
                  goal: seed.goal,
                  profile: GenreTagMap.profile(for: seed.book)
              ) else { return }
        for turn in seed.turns {
            try? await sessions.append(turn, to: created.id)
        }
        if let lastStage = seed.turns.last(where: { $0.role == .assistant })?.stage {
            try? await sessions.advanceStage(lastStage, for: created.id)
        }
        try? await sessions.finish(sessionID: created.id)
    }

    private func seedCards() async {
        for seed in DemoSeed.confirmedCards(catalog: catalog).prefix(DemoSeed.confirmedCardSeedCount) {
            try? await cards.saveDraft(seed.card, sourceTurnIDs: [])
            _ = try? await cards.confirmDraft(cardID: seed.card.id)
            cardMeta[seed.card.id] = seed.meta
        }

        let draft = DemoSeed.pendingDraft(catalog: catalog)
        try? await cards.saveDraft(draft.card, sourceTurnIDs: [])
        cardMeta[draft.card.id] = draft.meta
    }

    private func seedNotes() async {
        for note in DemoSeed.notes() {
            try? await coachNotes.save(note)
        }
    }

    /// Same seed through the demo actors, used only when the store is `.demo`.
    private func seedDemoData(_ demo: DemoBackend) async {
        for seed in DemoSeed.shelfEntries(catalog: catalog) {
            if let entry = try? await demo.shelf.add(seed.book, status: seed.status) {
                try? await demo.shelf.setProgress(entryID: entry.id, chapter: seed.progress)
            }
        }

        if let seed = DemoSeed.seedSession(catalog: catalog),
           let created = try? await demo.sessions.createSession(
               bookID: seed.book.id,
               goal: seed.goal,
               profile: GenreTagMap.profile(for: seed.book)
           ) {
            for turn in seed.turns {
                try? await demo.sessions.append(turn, to: created.id)
            }
            try? await demo.sessions.finish(sessionID: created.id)
        }

        for seed in DemoSeed.confirmedCards(catalog: catalog).prefix(DemoSeed.confirmedCardSeedCount) {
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
        case .memory:
            tab = .settings
        case .card:
            tab = .read
            presentedDraft = DemoSeed.cardShowcase(catalog: catalog)
        case .session:
            tab = .read
            await prepareSessionScreenshot()
        case .scope:
            tab = .read
            await prepareSessionScreenshot()
        case .bookDetail:
            tab = .read
            if let book = catalog.book(titled: "乡土中国") {
                readPath = [.book(book.id)]
            }
        case .chapters:
            tab = .read
            if let book = catalog.book(titled: "乡土中国") ?? entries.first?.book {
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
        case .weekly:
            tab = .archive
            archivePath = [.weekly]
        case .readerCases:
            tab = .settings
            settingsPath = [.readerCases]
            await refreshAll()
        case .comparison:
            tab = .read
            pendingComparison = SessionComparisonContext(
                sessionID: UUID(),
                turns: SessionComparison.candidates(from: DemoSeed.sessionTurns())
            )
        case .trash:
            tab = .archive
            if deletedCards.isEmpty, let card = confirmedCards.first {
                await deleteCard(card.id)
            }
            archivePath = [.trash]
        case .safety:
            tab = .read
            if let book = catalog.book(titled: "乡土中国") {
                await startSession(book: book)
            }
            if let active = activeSession {
                await respondToSafety(
                    SafetySignal(category: .selfHarm, matchedPhrase: "screenshot"),
                    sessionID: active.id,
                    triggerTurnID: nil
                )
            }
        case .cardDetail:
            tab = .archive
            if let card = confirmedCards.first {
                archivePath = [.card(card.id)]
            }
        case .sessionStream:
            tab = .read
            await prepareSessionScreenshot()
            await sendTurn("我表哥那次借钱，其实让我有点不舒服。")
        case .voice, .voiceReview:
            tab = .read
            await prepareSessionScreenshot()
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
        resetSessionMemorySelection()
        sessionTurns = turns
        sessionStage = turns.last(where: { $0.stage != nil })?.stage ?? .challenge
        lastCoachMoveID = nil
        pendingRepair = nil
    }

    // MARK: Refresh

    private func refreshSyncStatus() async {
        let status = await CloudKitSyncProbe().status()
        syncStatus = status
    }

    func refreshAll() async {
        entries = (try? await shelf.entries()) ?? []
        await reloadChapterTitles()
        confirmedCards = (try? await cards.cards(bookID: nil)) ?? []
        deletedCards = (try? await cards.deletedCards()) ?? []
        drafts = (try? await cards.drafts()) ?? []
        sessionHistory = (try? await sessions.allSessions()) ?? []
        notes = (try? await coachNotes.notes()) ?? []
        feedbackRecords = await feedbackLog.feedbackEvents()
        readerCases = await readerCaseLog.readerCases()
        preferenceProposal = readerCasesEnabled
            ? PreferenceProposalEngine().propose(
                cases: readerCases,
                existingNotes: notes,
                dismissedIDs: dismissedPreferenceIDs
            )
            : nil
        await hydrateReviewStances()
        await writeExportFile()
    }

    /// Reviews live in the store; the UI reads them through app-side metadata.
    /// Without this, stances (and the weekly review) reset on every launch.
    private func hydrateReviewStances() async {
        for card in confirmedCards {
            let history = (try? await cards.reviews(of: card.id)) ?? []
            reviewsByCard[card.id] = history
            guard let latest = history.first else { continue }
            var meta = meta(for: card.id)
            meta.stance = latest.stance
            if let note = latest.note { meta.reviewNote = note }
            cardMeta[card.id] = meta
        }
    }

    private func writeExportFile() async {
        let document = exportDocument()

        let markdownURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("读透-导出.md")
        do {
            try exportService.markdown(document).write(to: markdownURL, atomically: true, encoding: .utf8)
            exportURL = markdownURL
        } catch {
            exportURL = nil
        }

        let jsonURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("读透-导出.json")
        do {
            try exportService.jsonData(document).write(to: jsonURL, options: .atomic)
            exportJSONURL = jsonURL
        } catch {
            exportJSONURL = nil
        }

        let events = await analytics.all()
        if let data = AnalyticsDiagnostics.exportJSON(events) {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("读透-诊断事件.json")
            do {
                try data.write(to: url, options: .atomic)
                diagnosticsURL = url
            } catch {
                diagnosticsURL = nil
            }
        } else {
            diagnosticsURL = nil
        }
    }

    private static func errorCode(for error: Error) -> String {
        if let llm = error as? LLMError {
            switch llm {
            case .unauthorized: return "unauthorized"
            case .insufficientBalance: return "balance"
            case .rateLimited: return "rate_limited"
            case .server: return "server"
            case .network: return "network"
            case .timeout: return "timeout"
            case .cancelled: return "cancelled"
            case .invalidResponse: return "invalid_response"
            }
        }
        if let core = error as? CoreError {
            switch core {
            case .invalidContext: return "invalid_context"
            case .notImplemented: return "not_implemented"
            case .decodingFailed: return "decoding"
            case .limitReached: return "limit"
            case .cloudKitUnavailable: return "cloudkit"
            }
        }
        return "unknown"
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
        var meta = cardMeta[cardID] ?? DemoCardMeta(
            bookID: nil,
            bookTitle: "",
            chapterTitle: "",
            createdAt: .now,
            sources: [:],
            stance: nil,
            reviewNote: nil,
            lastReviewedAt: nil
        )
        // The store's own book association wins as soon as Core can carry it
        // back (plan-v0.3 gap C); the in-memory meta is the fallback.
        if let storedBookID = snapshot(for: cardID)?.bookID {
            meta.bookID = storedBookID
            if meta.bookTitle.isEmpty {
                meta.bookTitle = book(forID: storedBookID)?.title ?? ""
            }
        }
        return meta
    }

    private func snapshot(for cardID: UUID) -> CardSnapshot? {
        confirmedCards.first { $0.id == cardID } ?? drafts.first { $0.id == cardID }
    }

    func cards(forBookID bookID: UUID?) -> [CardSnapshot] {
        guard let bookID else { return confirmedCards }
        return confirmedCards.filter { ($0.bookID ?? meta(for: $0.id).bookID) == bookID }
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
            let entry = try await shelf.add(book)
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

    // MARK: Chapters

    /// Always returns the current titles for the reader. Falls back to the
    /// catalog defaults only before the first load has happened.
    func chapterTitles(for book: BookSnapshot) -> [String] {
        chapterTitlesByBook[book.id] ?? DemoChapters.titles(for: book)
    }

    func chapterCount(for book: BookSnapshot) -> Int {
        chapterTitles(for: book).count
    }

    func chapterTitle(for book: BookSnapshot, at index: Int) -> String {
        let titles = chapterTitles(for: book)
        guard !titles.isEmpty else { return "未分章" }
        return titles[min(max(index, 0), titles.count - 1)]
    }

    /// Loads every shelf book's titles; a missing record is seeded once from
    /// the bundled catalog defaults. `[]` is preserved (the reader deleted all).
    private func reloadChapterTitles() async {
        var map: [UUID: [String]] = [:]
        for entry in entries {
            let bookID = entry.book.id
            let stored: [String]?
            do {
                stored = try await shelf.chapterTitles(for: bookID)
            } catch {
                stored = nil
            }
            if let stored {
                map[bookID] = stored
            } else {
                let defaults = DemoChapters.titles(for: entry.book)
                try? await shelf.setChapterTitles(defaults, for: bookID)
                map[bookID] = defaults
            }
        }
        chapterTitlesByBook = map
    }

    func addChapter(to book: BookSnapshot, title: String) async {
        var titles = chapterTitles(for: book)
        guard titles.count < 200 else {
            showToast("最多 200 章")
            return
        }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = trimmed.isEmpty ? "第 \(titles.count + 1) 章" : trimmed
        titles.append(finalTitle)
        try? await shelf.setChapterTitles(titles, for: book.id)
        chapterTitlesByBook[book.id] = titles
        RDHaptic.success()
        showToast("已添加第 \(titles.count) 章")
    }

    @discardableResult
    func renameChapter(in book: BookSnapshot, at index: Int, to newTitle: String) async -> Bool {
        var titles = chapterTitles(for: book)
        guard titles.indices.contains(index) else { return false }
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showToast("章节名不能为空")
            return false
        }
        titles[index] = trimmed
        try? await shelf.setChapterTitles(titles, for: book.id)
        chapterTitlesByBook[book.id] = titles
        RDHaptic.success()
        showToast("已改名")
        return true
    }

    func deleteChapter(in book: BookSnapshot, at index: Int) async {
        var titles = chapterTitles(for: book)
        guard titles.indices.contains(index) else { return }
        let removed = titles.remove(at: index)
        try? await shelf.setChapterTitles(titles, for: book.id)
        chapterTitlesByBook[book.id] = titles

        if let currentEntry = entry(forBookID: book.id) {
            var current = currentEntry.progressChapter
            if index < current {
                current -= 1
            }
            current = max(0, min(current, max(titles.count - 1, 0)))
            try? await shelf.setProgress(entryID: currentEntry.id, chapter: current)
        }
        await refreshAll()
        showToast("已删除「\(removed)」")
    }

    func advanceChapter(_ shelfEntry: ShelfEntrySnapshot) async {
        let book = shelfEntry.book
        let total = chapterCount(for: book)
        guard total > 0 else {
            showToast("还没有章节，先在「章节」里加一章")
            return
        }
        let current = entry(forBookID: book.id)?.progressChapter ?? shelfEntry.progressChapter
        try? await shelf.setProgress(entryID: shelfEntry.id, chapter: min(current + 1, total - 1))
        await refreshAll()
        let after = entry(forBookID: book.id)?.progressChapter ?? current
        showToast("读到第 \(after + 1) 章 · \(chapterTitle(for: book, at: after))")
    }

    func markFinished(_ shelfEntry: ShelfEntrySnapshot) async {
        let total = chapterCount(for: shelfEntry.book)
        try? await shelf.setStatus(entryID: shelfEntry.id, status: .finished)
        try? await shelf.setProgress(entryID: shelfEntry.id, chapter: max(total - 1, 0))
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

    /// Maps the catalog's Chinese labels onto the coach-v1 tag domain
    /// (`GenreTagMap`), so the move bank can filter by subgenre/mode instead of
    /// rejecting every move because the label was Chinese.
    static func coachProfile(for book: BookSnapshot) -> ProfileContext {
        GenreTagMap.profile(for: book)
    }

    // MARK: Session memory consent

    /// Cards the reader still allows to be remembered, newest-first.
    var memoryEligibleCards: [CardSnapshot] {
        MemoryScope.eligible(from: confirmedCards, disabledCardIDs: memoryDisabledCardIDs)
    }

    /// The exact cards the active session will send. Ordering follows
    /// `confirmedCards` (newest-first) so the scope sheet is predictable.
    var sessionMemoryCards: [CardSnapshot] {
        confirmedCards.filter { sessionMemoryCardIDs.contains($0.id) }
    }

    func isRemembered(_ cardID: UUID) -> Bool {
        !memoryDisabledCardIDs.contains(cardID)
    }

    /// Persistent per-card switch ("AI 记得什么"). Turning a card off also
    /// removes it from the current session immediately.
    func setRemembered(_ cardID: UUID, _ remembered: Bool) {
        if remembered {
            memoryDisabledCardIDs.remove(cardID)
        } else {
            memoryDisabledCardIDs.insert(cardID)
            sessionMemoryCardIDs.remove(cardID)
        }
        settings.setMemoryDisabledCardIDs(memoryDisabledCardIDs)
        RDHaptic.select()
        showToast(remembered ? "下次会话会记得这张卡" : "这张卡不再进入后续会话")
    }

    /// Toggle one card for the active session. Returns false at the 3-card
    /// ceiling so the sheet can explain instead of silently ignoring the tap.
    @discardableResult
    func toggleSessionMemory(for cardID: UUID) -> Bool {
        var scope = MemoryScope(includedCardIDs: sessionMemoryCardIDs)
        let accepted = scope.toggle(cardID)
        if accepted {
            sessionMemoryCardIDs = scope.includedCardIDs
            RDHaptic.select()
        } else {
            RDHaptic.warning()
        }
        return accepted
    }

    /// New sessions default to the two newest cards the reader has not switched
    /// off. Called only at the start of a session, never mid-conversation.
    private func resetSessionMemorySelection() {
        sessionMemoryCardIDs = MemoryScope.defaultIncluded(
            from: confirmedCards,
            disabledCardIDs: memoryDisabledCardIDs
        )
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
        await analytics.log(.sessionStart, props: ["mode": profile.mode?.rawValue ?? "none"])
        safetySignal = nil
        activeSession = ActiveSession(snapshot: created, book: book, goal: "")
        resetSessionMemorySelection()
        sessionTurns = [opening]
        sessionStage = .retell
        lastCoachMoveID = nil
        pendingRepair = nil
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
        try? await sessions.setGoal(trimmed, for: active.id)
    }

    func skipGoal() {
        goalSkipped = true
    }

    func sendTurn(_ text: String) async {
        guard safetySignal == nil else {
            showToast("这次先停在这里。想继续读书，结束这次会话再开始。")
            return
        }
        guard let active = activeSession, !isThinking else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let userTurn = TurnSnapshot(role: .user, content: trimmed)
        try? await sessions.append(userTurn, to: active.id)

        if let signal = SafetySignalDetector.detect(in: trimmed) {
            await respondToSafety(signal, sessionID: active.id, triggerTurnID: userTurn.id)
            return
        }
        sessionTurns = (try? await sessions.turns(in: active.id)) ?? sessionTurns + [userTurn]
        lastFeedback = nil
        isThinking = true
        streamingText = ""

        let repair = pendingRepair
        pendingRepair = nil
        var context = buildContext(active: active, turns: sessionTurns, repair: repair)
        let plan = candidatePlan(for: context.profile, from: context.stage)
        // The plan may fall back to a profile without `mode` (see `candidatePlan`);
        // the prompt and the candidates must describe the same profile.
        context.profile = plan.profile
        let moves = RepairPolicy.candidates(plan.moves, repair: repair)

        do {
            guard !moves.isEmpty else {
                throw CoreError.invalidContext("no candidates for \(plan.profile.genre.rawValue)")
            }
            let result = try await coach.respond(context: context, candidates: moves)
            await reveal(result)
            await completeCoachTurn(result, active: active)
            await analytics.log(.turnSent, props: ["model": modelName, "outcome": "ok"])
        } catch {
            await analytics.log(.aiError, props: ["error_code": Self.errorCode(for: error), "model": modelName])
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
    ///
    /// A mapped `mode` narrows the bank further, so the plan is retried once
    /// without it when the narrowed profile has no candidates ahead of the
    /// reader. That keeps `practical`/`science` from getting stuck: the filter
    /// can only make the plan *different*, never permanently empty.
    private func candidatePlan(
        for profile: ProfileContext,
        from current: ReadingStage
    ) -> (profile: ProfileContext, stage: ReadingStage, moves: [CoachMove]) {
        if let plan = forwardPlan(for: profile, from: current) { return plan }
        if profile.mode != nil {
            var relaxed = profile
            relaxed.mode = nil
            if let plan = forwardPlan(for: relaxed, from: current) { return plan }
        }
        return (profile, current, [])
    }

    private func forwardPlan(
        for profile: ProfileContext,
        from current: ReadingStage
    ) -> (profile: ProfileContext, stage: ReadingStage, moves: [CoachMove])? {
        let forward = [1, 2].compactMap { delta in
            ReadingStage.allCases.first { $0.order == current.order + delta }
        }
        for stage in forward {
            let moves = moveLibrary.candidates(for: profile, stage: stage, limit: 5)
            if !moves.isEmpty { return (profile, stage, moves) }
        }
        let here = moveLibrary.candidates(for: profile, stage: current, limit: 5)
        if !here.isEmpty { return (profile, current, here) }
        let wrapUp = moveLibrary.candidates(for: profile, stage: .internalize, limit: 5)
        return wrapUp.isEmpty ? nil : (profile, .internalize, wrapUp)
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
        lastCoachMoveID = output.moveID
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

    private func buildContext(
        active: ActiveSession,
        turns: [TurnSnapshot],
        repair: RepairRequest? = nil
    ) -> CoachContext {
        let readerSelection: ReaderCaseSelection
        let userTurnCount = turns.filter { $0.role == .user }.count
        if readerCasesEnabled && !ReaderCaseInjectionPolicy.shouldExplore(userTurnCount: userTurnCount) {
            readerSelection = ReaderCaseRetriever().retrieve(
                for: active.profile.genre,
                stage: sessionStage,
                moveID: lastCoachMoveID ?? "",
                from: readerCases
            )
        } else {
            readerSelection = ReaderCaseSelection()
        }
        return contextBuilder.build(
            goal: active.goal.isEmpty ? nil : active.goal,
            profile: active.profile,
            stage: sessionStage,
            turns: turns,
            cards: sessionMemoryCards,
            notes: preferencesEnabled ? notes : [],
            readerCases: readerSelection,
            repair: repair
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
            case .cloudKitUnavailable:
                return "这台设备暂时用不了 iCloud 同步，数据先留在本机。"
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
        let signal: FeedbackSignal
        switch feedback {
        case .helped: signal = .helped
        case .missed: signal = .missed
        case .lecture: signal = .lecture
        case .skip: signal = .skipped
        }
        let record = FeedbackRecord(
            sessionID: activeSession?.id,
            turnID: sessionTurns.last(where: { $0.role == .assistant })?.id,
            signal: signal,
            model: modelName,
            coachVersion: "coach-v1",
            moveID: lastCoachMoveID
        )
        pendingRepair = RepairPolicy.request(for: signal, previousMoveID: lastCoachMoveID)
        let profile = activeSession?.profile.genre
        let stage = sessionStage
        let move = lastCoachMoveID ?? ""
        let text = sessionTurns.last(where: { $0.role == .user })?.content ?? ""
        Task {
            await feedbackLog.logFeedback(record)
            if let profile,
               let readerCase = ReaderCaseBuilder().make(
                   feedback: record,
                   profile: profile,
                   stage: stage,
                   moveID: move,
                   userText: text
               ) {
                await readerCaseLog.logReaderCase(readerCase)
            }
            await refreshAll()
        }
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

    // MARK: Reader cases (management)

    func setReaderCasesEnabled(_ enabled: Bool) async {
        readerCasesEnabled = enabled
        settings.setReaderCasesEnabled(enabled)
        await refreshAll()
        showToast(enabled ? "会让过去的反馈帮助陪读" : "不再使用过去的反馈")
    }

    func deleteReaderCase(id: UUID) async {
        await readerCaseLog.deleteReaderCase(id: id)
        await refreshAll()
    }

    // MARK: Preference proposal (L2)

    func acceptPreferenceProposal() async {
        guard let proposal = preferenceProposal else { return }
        guard notes.count < 5 else {
            showToast("偏好最多 5 条")
            return
        }
        try? await coachNotes.save(CoachNoteSnapshot(text: proposal.text, enabled: true))
        await refreshAll()
        showToast("记下了这条偏好")
    }

    func dismissPreferenceProposal() {
        guard let proposal = preferenceProposal else { return }
        var ids = dismissedPreferenceIDs
        ids.insert(proposal.id)
        dismissedPreferenceIDs = ids
        settings.setDismissedPreferenceIDs(ids)
        preferenceProposal = nil
        showToast("这次先不记")
    }

    /// High-risk input stops the coaching loop: one plain response, a local
    /// SafetyEvent, and no card draft when the session ends.
    private func respondToSafety(
        _ signal: SafetySignal,
        sessionID: UUID,
        triggerTurnID: UUID?
    ) async {
        safetySignal = signal.category
        let reply = TurnSnapshot(
            role: .assistant,
            content: signal.category.responseText,
            stage: sessionStage
        )
        try? await sessions.append(reply, to: sessionID)
        sessionTurns = (try? await sessions.turns(in: sessionID)) ?? sessionTurns + [reply]
        await safetyLog.logSafety(
            SafetyEventRecord(
                sessionID: sessionID,
                turnID: triggerTurnID,
                category: signal.category
            )
        )
        isThinking = false
        streamingText = ""
        await refreshAll()
    }

    func endSession() async {
        guard let active = activeSession else { return }
        try? await sessions.finish(sessionID: active.id)
        if safetySignal != nil {
            safetySignal = nil
            activeSession = nil
            sessionTurns = []
            await refreshAll()
            showToast("这次先不生成卡片，先照顾好自己。")
            return
        }
        let bundle = DemoDraftBuilder.make(book: active.book, goal: active.goal, turns: sessionTurns)
        let sourceTurnIDs = sessionTurns.filter { $0.role == .user }.map(\.id)
        let comparisonTurns = SessionComparison.candidates(from: sessionTurns)
        let endedSessionID = active.id
        try? await cards.saveDraft(bundle.card, sourceTurnIDs: sourceTurnIDs)
        cardMeta[bundle.card.id] = bundle.meta
        activeSession = nil
        sessionTurns = []
        presentedDraft = bundle
        pendingComparison = SessionComparison.hasEnoughToCompare(comparisonTurns)
            ? SessionComparisonContext(sessionID: endedSessionID, turns: comparisonTurns)
            : nil
        await refreshAll()
    }

    func abandonSession() async {
        guard let active = activeSession else { return }
        try? await sessions.deleteSession(id: active.id)
        activeSession = nil
        sessionTurns = []
        isThinking = false
        streamingText = ""
        await refreshAll()
    }

    func deleteSession(_ sessionID: UUID) async {
        try? await sessions.deleteSession(id: sessionID)
        await refreshAll()
        showToast("这次陪读记录已删除")
    }

    // MARK: Closing comparison feedback

    func submitSessionComparison(bestID: UUID?, worstID: UUID?) async {
        guard let context = pendingComparison else { return }
        if let bestID, context.turns.contains(where: { $0.id == bestID }) {
            await feedbackLog.logFeedback(FeedbackRecord(
                sessionID: context.sessionID,
                turnID: bestID,
                signal: .helped,
                reasonTags: ["session_comparison"],
                note: "会话结束：哪一句帮到了你",
                coachVersion: "coach-v1"
            ))
        }
        if let worstID, context.turns.contains(where: { $0.id == worstID }) {
            await feedbackLog.logFeedback(FeedbackRecord(
                sessionID: context.sessionID,
                turnID: worstID,
                signal: .missed,
                reasonTags: ["session_comparison"],
                note: "会话结束：哪一句最废",
                coachVersion: "coach-v1"
            ))
        }
        pendingComparison = nil
        await refreshAll()
        showToast("记下了这次的对比反馈")
    }

    func skipSessionComparison() {
        pendingComparison = nil
    }

    func deleteFeedback(id: UUID) async {
        await feedbackLog.deleteFeedback(id: id)
        await refreshAll()
        showToast("反馈已删除")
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
            await analytics.log(.cardConfirm, props: ["stage": sessionStage.rawValue])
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

    // MARK: Card trash (30-day restore)

    func deleteCard(_ cardID: UUID) async {
        try? await cards.deleteCard(cardID: cardID)
        sessionMemoryCardIDs.remove(cardID)
        await refreshAll()
        RDHaptic.warning()
        showToast("已移到最近删除 · 30 天内可恢复")
    }

    func restoreCard(_ cardID: UUID) async {
        try? await cards.restoreCard(cardID: cardID)
        await refreshAll()
        RDHaptic.success()
        showToast("已恢复到档案")
    }

    func loadVersions(for cardID: UUID) async {
        versionsByCard[cardID] = (try? await cards.versions(of: cardID)) ?? []
    }

    @discardableResult
    func editCard(cardID: UUID, content: CardSnapshot) async -> CardSnapshot? {
        // Compare against the card as it was before this save: only fields
        // whose text actually changed are "你改过的". Untouched fields keep
        // their existing source; a card with no meta starts from 你的原话.
        let previous = snapshot(for: cardID)
        let hadMeta = cardMeta[cardID] != nil
        do {
            let updated = try await cards.editCard(cardID: cardID, with: content, deviceID: "demo-device")
            var meta = meta(for: cardID)
            var sources: [CardFieldKey: CardSourceKind] = hadMeta ? meta.sources : [:]
            for key in CardFieldKey.allCases {
                let didChange = previous.map {
                    $0.value(for: key) != updated.value(for: key)
                } ?? true
                if didChange {
                    sources[key] = .edited
                } else if sources[key] == nil, !hadMeta {
                    sources[key] = .user
                }
            }
            meta.sources = sources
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

    /// Single write path for the values that must survive a cold launch.
    ///
    /// Called from the property observers, so writes made directly through the
    /// settings bindings (`app.modelName = …`, `app.preferencesEnabled = …`,
    /// `app.didOnboard = true`) persist without the views knowing about it.
    /// Guarded during `init`, so restoring state never writes it back.
    private func persistSettings() {
        guard !isRestoringPersistedState else { return }
        settings.setOnboardingCompleted(didOnboard)
        settings.setSelectedProviderID(selectedProviderID)
        settings.setModelName(modelName)
        settings.setPreferencesEnabled(preferencesEnabled)
    }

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
        settings.setDemoDataCleared(true)
        if let demo = demoBackend {
            await demo.shelf.removeAll()
            await demo.sessions.removeAll()
            await demo.cards.removeAll()
            await demo.notes.removeAll()
        } else {
            // Sessions are erased first: their transcripts are the most
            // sensitive rows and "delete all data" must actually delete them.
            try? await sessions.eraseAllSessions()
            for entry in (try? await shelf.entries()) ?? [] {
                try? await shelf.remove(entryID: entry.id)
            }
            // Books hold the (now optional) chapter titles; clear those rows
            // too so "delete all data" leaves no catalog metadata behind.
            try? await shelf.eraseAllBooks()
            // Hard delete: `deleteCard` is a 30-day soft delete, which would
            // leave card text in the database after "delete all data".
            try? await cards.eraseAllCards()
            for note in (try? await coachNotes.notes()) ?? [] {
                try? await coachNotes.remove(id: note.id)
            }
            _ = await feedbackLog.eraseAllFeedback()
            _ = await readerCaseLog.eraseAllReaderCases()
            _ = await safetyLog.eraseAllSafety()
            _ = await analytics.eraseAll()
        }
        // The BYOK key is data too: "delete all" must not leave a credential
        // behind. Memory and Keychain are cleared together.
        try? keyStore.removeKey(for: currentProvider.id)
        apiKey = ""
        keyStatus = .missing
        chapterTitlesByBook = [:]
        memoryDisabledCardIDs = []
        sessionMemoryCardIDs = []
        settings.setMemoryDisabledCardIDs([])
        dismissedPreferenceIDs = []
        settings.setDismissedPreferenceIDs([])
        readerCasesEnabled = true
        settings.setReaderCasesEnabled(true)
        preferenceProposal = nil
        pendingComparison = nil
        activeSession = nil
        presentedDraft = nil
        cardMeta = [:]
        versionsByCard = [:]
        reviewsByCard = [:]
        sessionTurns = []
        readPath = []
        archivePath = []
        settingsPath = []
        await refreshAll()
        showToast("演示数据已清空")
    }

    // MARK: Weekly review

    /// P1: seven local days of already-confirmed cards. Pure aggregation, no
    /// model call, so it works offline and cannot invent content.
    func weeklyReviewDocument(now: Date = .now) -> WeeklyReviewDocument {
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: now).addingTimeInterval(24 * 60 * 60)
        let start = end.addingTimeInterval(-7 * 24 * 60 * 60)
        let cards = confirmedCards.compactMap { card -> WeeklyCard? in
            let meta = meta(for: card.id)
            guard meta.createdAt >= start, meta.createdAt < end else { return nil }
            return WeeklyCard(
                card: card,
                bookTitle: meta.bookTitle,
                confirmedAt: meta.createdAt,
                stance: meta.stance
            )
        }
        let label = "\(RDDate.day(start)) – \(RDDate.day(end.addingTimeInterval(-1)))"
        let weeklyFeedback = feedbackRecords.filter { $0.createdAt >= start && $0.createdAt < end }
        return WeeklyReviewBuilder().build(
            cards: cards,
            notes: notes,
            feedback: weeklyFeedback,
            periodStart: start,
            periodEnd: end,
            periodLabel: label
        )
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
        exportService.markdown(exportDocument())
    }

    /// Bridges app-side metadata (book/chapter/provenance/stance) into the pure
    /// Core formatter, so the export rules themselves are unit-tested.
    private func exportDocument() -> ExportDocument {
        func entry(_ card: CardSnapshot) -> CardExportEntry {
            let meta = meta(for: card.id)
            var labels: [CardFieldKey: String] = [:]
            for (key, value) in meta.sources {
                labels[key] = value.rawValue
            }
            return CardExportEntry(
                card: card,
                bookTitle: meta.bookTitle,
                chapterTitle: meta.chapterTitle,
                sourceLabels: labels,
                stance: meta.stance
            )
        }
        return ExportDocument(
            confirmed: confirmedCards.map(entry),
            drafts: drafts.map(entry),
            notes: notes,
            exportedAtLabel: RDDate.short(.now)
        )
    }
}
