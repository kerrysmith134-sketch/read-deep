import Foundation

// =============================================================================
// ReadDeepCore public contracts — FROZEN for v0.1.
//
// Owner: lead. Backend implements against these; frontend consumes them;
// tests assert them. Do NOT change signatures in a feature branch. If a change
// is genuinely required, stop and report it to the lead.
//
// Source of truth: docs/01-PRD.md (v0.5.3), docs/04-METHODOLOGY.md,
// docs/05-GENRE-METHODOLOGY.md, docs/02-ARCHITECTURE.md.
// =============================================================================

// MARK: - Errors

public enum CoreError: Error, Equatable, Sendable {
    case notImplemented(String)
    case invalidContext(String)
    case decodingFailed(String)
    case limitReached(String)
    /// CloudKit mode was requested but cannot run on this build/device.
    case cloudKitUnavailable(String)
}

// MARK: - Reading stage

/// The six hidden stages. The user never sees these as a checklist.
public enum ReadingStage: String, CaseIterable, Codable, Sendable, Equatable {
    case retell
    case clarify
    case reason
    case challenge
    case transfer
    case internalize

    public var order: Int {
        switch self {
        case .retell: 0
        case .clarify: 1
        case .reason: 2
        case .challenge: 3
        case .transfer: 4
        case .internalize: 5
        }
    }

    public var displayName: String {
        switch self {
        case .retell: "复述"
        case .clarify: "澄清"
        case .reason: "推理"
        case .challenge: "挑战"
        case .transfer: "迁移"
        case .internalize: "内化"
        }
    }
}

// MARK: - Genre

public enum GenreProfile: String, CaseIterable, Codable, Sendable, Equatable {
    case literature
    case philosophy
    case science
    case history
    case mathematics
    case practical

    public var displayName: String {
        switch self {
        case .literature: "文学"
        case .philosophy: "哲学"
        case .science: "科学"
        case .history: "历史"
        case .mathematics: "数学"
        case .practical: "实用"
        }
    }
}

/// Reading modes are profile-scoped labels; they are short tags sent to the
/// model, never book content.
public enum ReadingMode: String, CaseIterable, Codable, Sendable, Equatable {
    // literature
    case story
    case character
    case craft
    case theme
    case closeReading = "close_reading"
    case interpretation
    case imagery
    case perspective
    case context
    case significance
    // philosophy
    case argument
    case concept
    case rebuttal
    case critique
    // science
    case question
    case method
    case conclusion
    case limitation
    // history
    case source
    case causation
    case narrative
    // mathematics
    case definition
    case proof
    case theorem
    case example
    case application
    // practical
    case framework
    case evidence
    case applicability
    case action

    public var displayName: String {
        switch self {
        case .story: "进入故事"
        case .character: "理解人物"
        case .craft: "看写法"
        case .theme: "看主题"
        case .closeReading: "细读"
        case .interpretation: "解释"
        case .imagery: "意象"
        case .perspective: "视角"
        case .context: "语境"
        case .significance: "意义"
        case .argument: "抓论证"
        case .concept: "查概念"
        case .rebuttal: "找反驳"
        case .critique: "批判"
        case .question: "看问题"
        case .method: "看方法"
        case .conclusion: "看结论"
        case .limitation: "看局限"
        case .source: "看史料"
        case .causation: "看因果"
        case .narrative: "看叙事"
        case .definition: "懂定义"
        case .proof: "懂证明"
        case .theorem: "看定理"
        case .example: "看例子"
        case .application: "会应用"
        case .framework: "抓框架"
        case .evidence: "找证据"
        case .applicability: "看适用"
        case .action: "行动"
        }
    }
}

/// The three short tags the model is allowed to see about the book.
public struct ProfileContext: Codable, Sendable, Equatable {
    public var genre: GenreProfile
    public var subgenre: String?
    public var mode: ReadingMode?
    /// At most one secondary lens (mixed genre). Optional.
    public var secondaryLens: GenreProfile?

    public init(
        genre: GenreProfile,
        subgenre: String? = nil,
        mode: ReadingMode? = nil,
        secondaryLens: GenreProfile? = nil
    ) {
        self.genre = genre
        self.subgenre = subgenre
        self.mode = mode
        self.secondaryLens = secondaryLens
    }
}

// MARK: - Turns

public enum TurnRole: String, Codable, Sendable, Equatable {
    case user
    case assistant
}

public enum TurnStatus: String, Codable, Sendable, Equatable {
    case streaming
    case complete
    case failed
    case stopped
}

public struct TurnSnapshot: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var role: TurnRole
    public var content: String
    public var status: TurnStatus
    public var stage: ReadingStage?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        role: TurnRole,
        content: String,
        status: TurnStatus = .complete,
        stage: ReadingStage? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.status = status
        self.stage = stage
        self.createdAt = createdAt
    }
}

// MARK: - Thought cards

/// The five user-facing fields. Nil/empty means "left blank" — never invented.
public struct CardSnapshot: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    /// The book this card belongs to; nil only for legacy/corrupt rows.
    public var bookID: UUID?
    public var title: String
    /// 我的表达 — the user's own words. Title defaults to this.
    public var expression: String
    /// 当前判断
    public var judgment: String
    /// 我的依据
    public var evidence: String
    /// 我的疑问
    public var openQuestion: String
    /// 现实迁移
    public var transfer: String
    public var version: Int

    public init(
        id: UUID = UUID(),
        title: String = "",
        expression: String = "",
        judgment: String = "",
        evidence: String = "",
        openQuestion: String = "",
        transfer: String = "",
        version: Int = 1,
        bookID: UUID? = nil
    ) {
        self.id = id
        self.bookID = bookID
        self.title = title
        self.expression = expression
        self.judgment = judgment
        self.evidence = evidence
        self.openQuestion = openQuestion
        self.transfer = transfer
        self.version = version
    }
}

/// A soft-deleted card waiting in the 30-day trash. `deletedAt` is kept outside
/// `CardSnapshot` so the live payload stays free of lifecycle metadata.
public struct DeletedCardRecord: Identifiable, Sendable, Equatable {
    public var card: CardSnapshot
    public var deletedAt: Date
    public var id: UUID { card.id }

    public init(card: CardSnapshot, deletedAt: Date) {
        self.card = card
        self.deletedAt = deletedAt
    }
}

public struct CardVersionSnapshot: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var cardID: UUID
    public var parentVersionID: UUID?
    public var contentHash: String
    public var deviceID: String
    public var createdAt: Date
    public var snapshot: CardSnapshot

    public init(
        id: UUID = UUID(),
        cardID: UUID,
        parentVersionID: UUID? = nil,
        contentHash: String,
        deviceID: String,
        createdAt: Date = Date(),
        snapshot: CardSnapshot
    ) {
        self.id = id
        self.cardID = cardID
        self.parentVersionID = parentVersionID
        self.contentHash = contentHash
        self.deviceID = deviceID
        self.createdAt = createdAt
        self.snapshot = snapshot
    }
}

/// Field keys of the five-field card; used by draft validation.
public enum CardFieldKey: String, Codable, CaseIterable, Sendable, Equatable {
    case expression
    case judgment
    case evidence
    case openQuestion
    case transfer
}

/// One drafted field plus the user turns it is grounded in.
public struct CardDraftField: Codable, Sendable, Equatable {
    public var key: CardFieldKey
    public var text: String
    public var sourceTurnIDs: [UUID]

    public init(key: CardFieldKey, text: String, sourceTurnIDs: [UUID]) {
        self.key = key
        self.text = text
        self.sourceTurnIDs = sourceTurnIDs
    }
}

public struct CardDraftPayload: Codable, Sendable, Equatable {
    public var fields: [CardDraftField]

    public init(fields: [CardDraftField]) {
        self.fields = fields
    }
}

public struct CardDraftValidation: Sendable, Equatable {
    public var accepted: [CardDraftField]
    public var dropped: [CardDraftField]
    public var reasons: [String]

    public init(accepted: [CardDraftField], dropped: [CardDraftField], reasons: [String]) {
        self.accepted = accepted
        self.dropped = dropped
        self.reasons = reasons
    }
}

// MARK: - Review stance

public struct CardReviewRecord: Identifiable, Sendable, Equatable {
    public var id: UUID
    public var cardID: UUID
    public var versionID: UUID
    public var stance: ReviewStance
    public var note: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        cardID: UUID,
        versionID: UUID,
        stance: ReviewStance,
        note: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.cardID = cardID
        self.versionID = versionID
        self.stance = stance
        self.note = note
        self.createdAt = createdAt
    }
}

public enum ReviewStance: String, Codable, CaseIterable, Sendable, Equatable {
    case agree
    case changed
    case applied
    case unclear

    public var displayName: String {
        switch self {
        case .agree: "仍认同"
        case .changed: "看法变了"
        case .applied: "已应用"
        case .unclear: "还没想明白"
        }
    }
}

// MARK: - Coach preferences (陪读偏好)

public struct CoachNoteSnapshot: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var text: String
    public var enabled: Bool

    public init(id: UUID = UUID(), text: String, enabled: Bool = true) {
        self.id = id
        self.text = text
        self.enabled = enabled
    }
}

// MARK: - Coach context

/// Everything the model may see for one coaching turn. Assembled by
/// ContextBuilder; intentionally contains no book title, author, ISBN,
/// chapter, or full text.
public struct CoachContext: Sendable, Equatable {
    public var goal: String?
    public var profile: ProfileContext
    public var stage: ReadingStage
    public var recentTurns: [TurnSnapshot]
    public var authorizedCards: [CardSnapshot]
    public var coachNotes: [CoachNoteSnapshot]
    /// The reader's own past cases, already ranked and capped. These are
    /// preferences ("what worked for this reader"), never book facts.
    public var readerCases: ReaderCaseSelection
    /// L1 repair: set for the single turn after a "没接住 / 太像讲课" reaction.
    public var repair: RepairRequest?

    public init(
        goal: String? = nil,
        profile: ProfileContext,
        stage: ReadingStage = .retell,
        recentTurns: [TurnSnapshot] = [],
        authorizedCards: [CardSnapshot] = [],
        coachNotes: [CoachNoteSnapshot] = [],
        readerCases: ReaderCaseSelection = ReaderCaseSelection(),
        repair: RepairRequest? = nil
    ) {
        self.goal = goal
        self.profile = profile
        self.stage = stage
        self.recentTurns = recentTurns
        self.authorizedCards = authorizedCards
        self.coachNotes = coachNotes
        self.readerCases = readerCases
        self.repair = repair
    }
}

public struct ContextLimits: Sendable, Equatable {
    public var recentTurns: Int
    public var authorizedCards: Int
    public var coachNotes: Int

    public init(recentTurns: Int = 6, authorizedCards: Int = 3, coachNotes: Int = 3) {
        self.recentTurns = recentTurns
        self.authorizedCards = authorizedCards
        self.coachNotes = coachNotes
    }

    public static let `default` = ContextLimits()
}

// MARK: - Moves

/// One entry of the question bank. `genre`/`subgenre`/`mode` may be the literal
/// "any" when the move is genre-agnostic.
public struct CoachMove: Identifiable, Codable, Sendable, Equatable {
    public var id: String
    public var genre: String
    public var subgenre: String?
    public var mode: String?
    /// Raw question-bank stage ("retell"…"internalize", plus the bank's
    /// non-six-stage values "any" / "orient", which never become candidates).
    public var stage: String
    public var userState: String?
    public var move: String
    public var examples: [String]
    public var whenNot: [String]
    public var expectedSignal: String?

    public init(
        id: String,
        genre: String = "any",
        subgenre: String? = nil,
        mode: String? = nil,
        stage: String,
        userState: String? = nil,
        move: String,
        examples: [String] = [],
        whenNot: [String] = [],
        expectedSignal: String? = nil
    ) {
        self.id = id
        self.genre = genre
        self.subgenre = subgenre
        self.mode = mode
        self.stage = stage
        self.userState = userState
        self.move = move
        self.examples = examples
        self.whenNot = whenNot
        self.expectedSignal = expectedSignal
    }
}

// MARK: - Coach output

/// The only structured output accepted from the model.
public struct CoachOutput: Codable, Sendable, Equatable {
    public var profile: GenreProfile
    public var stage: ReadingStage
    public var moveID: String
    public var acknowledgment: String
    public var question: String
    public var stop: Bool

    public init(
        profile: GenreProfile,
        stage: ReadingStage,
        moveID: String,
        acknowledgment: String,
        question: String,
        stop: Bool = false
    ) {
        self.profile = profile
        self.stage = stage
        self.moveID = moveID
        self.acknowledgment = acknowledgment
        self.question = question
        self.stop = stop
    }

    private enum CodingKeys: String, CodingKey {
        case profile
        case stage
        case moveID = "move_id"
        case acknowledgment
        case question
        case stop
    }
}

public struct CoachTurnResult: Sendable, Equatable {
    public var output: CoachOutput
    public var promptVersion: String
    public var candidateMoveIDs: [String]
    public var regenerated: Bool
    public var usedSafeFallback: Bool

    public init(
        output: CoachOutput,
        promptVersion: String,
        candidateMoveIDs: [String],
        regenerated: Bool = false,
        usedSafeFallback: Bool = false
    ) {
        self.output = output
        self.promptVersion = promptVersion
        self.candidateMoveIDs = candidateMoveIDs
        self.regenerated = regenerated
        self.usedSafeFallback = usedSafeFallback
    }
}

// MARK: - Guardrails

public enum GuardrailViolation: String, Codable, CaseIterable, Sendable, Equatable {
    case emptyQuestion
    case multipleQuestions
    case bannedPhrase
    case profileMismatch
    case illegalStageTransition
    case moveNotInCandidates
    case missingAcknowledgment
    case questionTooLong
}

public struct GuardrailReport: Sendable, Equatable {
    public var violations: [GuardrailViolation]
    public var details: [String]

    public init(violations: [GuardrailViolation] = [], details: [String] = []) {
        self.violations = violations
        self.details = details
    }

    public var isClean: Bool { violations.isEmpty }
}

// MARK: - Prompt

public struct PromptBundle: Sendable, Equatable {
    public var text: String
    /// Lowercase hex SHA-256 of `text`, recorded on every Turn.
    public var sha256: String
    public var version: String

    public init(text: String, sha256: String, version: String) {
        self.text = text
        self.sha256 = sha256
        self.version = version
    }
}

// MARK: - LLM

public struct ChatMessage: Codable, Sendable, Equatable {
    public enum Role: String, Codable, Sendable {
        case system
        case user
        case assistant
    }

    public var role: Role
    public var content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

public struct ChatRequest: Sendable, Equatable {
    public var model: String
    public var messages: [ChatMessage]
    public var temperature: Double
    public var maxTokens: Int
    public var jsonMode: Bool

    public init(
        model: String,
        messages: [ChatMessage],
        temperature: Double = 0.6,
        maxTokens: Int = 300,
        jsonMode: Bool = true
    ) {
        self.model = model
        self.messages = messages
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.jsonMode = jsonMode
    }
}

public enum TokenUsage: Sendable, Equatable {
    case reported(input: Int, output: Int)
    case estimated(input: Int, output: Int)

    public var total: Int {
        switch self {
        case let .reported(input, output), let .estimated(input, output):
            input + output
        }
    }
}

public enum LLMStreamEvent: Sendable, Equatable {
    case delta(String)
    case usage(TokenUsage)
}

public enum LLMError: Error, Equatable, Sendable {
    case unauthorized
    case insufficientBalance
    case rateLimited
    case server(status: Int)
    case network(String)
    case timeout
    case cancelled
    case invalidResponse(String)

    /// 5xx and network failures are retried once; auth/quota errors are not.
    public var isRetryable: Bool {
        switch self {
        case .server(let status): status >= 500
        case .network: true
        default: false
        }
    }
}

public protocol LLMClient: Sendable {
    func stream(_ request: ChatRequest) -> AsyncThrowingStream<LLMStreamEvent, Error>
}

/// Pure, line-oriented SSE decoding for OpenAI-compatible endpoints.
public enum SSEEvent: Sendable, Equatable {
    case json(String)
    case done
}

public struct SSEParser: Sendable {
    public init() {}

    /// Returns the event carried by a raw SSE line, or nil for blank lines,
    /// comments, and metadata lines (`event:`, `id:`, `retry:`).
    public func event(from line: String) -> SSEEvent? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix(":") { return nil }
        guard trimmed.hasPrefix("data:") else { return nil }
        var payload = trimmed.dropFirst("data:".count)
        if payload.hasPrefix(" ") {
            payload = payload.dropFirst()
        }
        let body = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if body == "[DONE]" { return .done }
        if body.isEmpty { return nil }
        return .json(body)
    }
}

// MARK: - Providers & keys

public struct LLMProvider: Identifiable, Codable, Sendable, Equatable {
    public var id: String
    public var displayName: String
    public var baseURL: URL
    public var defaultModel: String
    public var isCustom: Bool

    public init(
        id: String,
        displayName: String,
        baseURL: URL,
        defaultModel: String,
        isCustom: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.baseURL = baseURL
        self.defaultModel = defaultModel
        self.isCustom = isCustom
    }
}

public enum LLMProviderPresets {
    public static let all: [LLMProvider] = [
        LLMProvider(
            id: "agnes",
            displayName: "Agnes",
            baseURL: URL(string: "https://apihub.agnes-ai.com/v1")!,
            defaultModel: "agnes-3.0-flash"
        ),
        LLMProvider(
            id: "zhipu",
            displayName: "智谱",
            baseURL: URL(string: "https://open.bigmodel.cn/api/paas/v4")!,
            defaultModel: "glm-4-flash"
        ),
        LLMProvider(
            id: "qwen",
            displayName: "通义千问",
            baseURL: URL(string: "https://dashscope.aliyuncs.com/compatible-mode/v1")!,
            defaultModel: "qwen-plus"
        ),
        LLMProvider(
            id: "deepseek",
            displayName: "DeepSeek",
            baseURL: URL(string: "https://api.deepseek.com")!,
            defaultModel: "deepseek-chat"
        ),
        LLMProvider(
            id: "moonshot",
            displayName: "Moonshot",
            baseURL: URL(string: "https://api.moonshot.cn/v1")!,
            defaultModel: "moonshot-v1-8k"
        ),
        LLMProvider(
            id: "siliconflow",
            displayName: "SiliconFlow",
            baseURL: URL(string: "https://api.siliconflow.cn/v1")!,
            defaultModel: "Qwen/Qwen2.5-7B-Instruct"
        ),
        LLMProvider(
            id: "custom",
            displayName: "自定义",
            baseURL: URL(string: "https://example.com/v1")!,
            defaultModel: "",
            isCustom: true
        ),
    ]
}

public protocol APIKeyStoring: Sendable {
    func save(_ key: String, for providerID: String) throws
    func key(for providerID: String) throws -> String?
    func removeKey(for providerID: String) throws
}

// MARK: - Shelf

public enum ShelfStatus: String, Codable, CaseIterable, Sendable, Equatable {
    case wantToRead
    case reading
    case finished

    public var displayName: String {
        switch self {
        case .wantToRead: "想读"
        case .reading: "在读"
        case .finished: "读完"
        }
    }
}

public struct BookSnapshot: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var author: String
    public var genre: GenreProfile
    public var subgenre: String?
    public var isbn: String?
    public var workKey: String?
    public var pinyin: String?
    public var pinyinInitials: String?
    public var hotScore: Double

    public init(
        id: UUID = UUID(),
        title: String,
        author: String = "",
        genre: GenreProfile = .practical,
        subgenre: String? = nil,
        isbn: String? = nil,
        workKey: String? = nil,
        pinyin: String? = nil,
        pinyinInitials: String? = nil,
        hotScore: Double = 0
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.genre = genre
        self.subgenre = subgenre
        self.isbn = isbn
        self.workKey = workKey
        self.pinyin = pinyin
        self.pinyinInitials = pinyinInitials
        self.hotScore = hotScore
    }
}

public struct ShelfEntrySnapshot: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var book: BookSnapshot
    public var status: ShelfStatus
    public var progressChapter: Int
    public var lastOpenedAt: Date?

    public init(
        id: UUID = UUID(),
        book: BookSnapshot,
        status: ShelfStatus = .wantToRead,
        progressChapter: Int = 0,
        lastOpenedAt: Date? = nil
    ) {
        self.id = id
        self.book = book
        self.status = status
        self.progressChapter = progressChapter
        self.lastOpenedAt = lastOpenedAt
    }
}

public enum ShelfError: Error, Equatable, Sendable {
    case activeReadingLimitReached(limit: Int)
    case entryNotFound(UUID)
}

// MARK: - Session

public struct SessionSnapshot: Codable, Sendable, Equatable {
    public var id: UUID
    public var bookID: UUID
    public var goal: String?
    public var profile: ProfileContext
    public var stage: ReadingStage
    public var turnCount: Int
    public var isFinished: Bool
    /// When the session was started (for the book's 陪读记录 list).
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        bookID: UUID,
        goal: String? = nil,
        profile: ProfileContext,
        stage: ReadingStage = .retell,
        turnCount: Int = 0,
        isFinished: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.bookID = bookID
        self.goal = goal
        self.profile = profile
        self.stage = stage
        self.turnCount = turnCount
        self.isFinished = isFinished
        self.createdAt = createdAt
    }
}

public struct SessionLimits: Sendable, Equatable {
    public var maxActiveBooks: Int
    public var maxTurnsPerSession: Int
    public var maxInputTokens: Int
    public var maxOutputTokens: Int
    public var dailyBudgetCNY: Decimal

    public init(
        maxActiveBooks: Int = 2,
        maxTurnsPerSession: Int = 40,
        maxInputTokens: Int = 6_000,
        maxOutputTokens: Int = 300,
        dailyBudgetCNY: Decimal = 5
    ) {
        self.maxActiveBooks = maxActiveBooks
        self.maxTurnsPerSession = maxTurnsPerSession
        self.maxInputTokens = maxInputTokens
        self.maxOutputTokens = maxOutputTokens
        self.dailyBudgetCNY = dailyBudgetCNY
    }

    public static let `default` = SessionLimits()
}

// MARK: - Repositories

public protocol ShelfRepository: Sendable {
    func entries() async throws -> [ShelfEntrySnapshot]
    func add(_ book: BookSnapshot) async throws -> ShelfEntrySnapshot
    func setStatus(entryID: UUID, status: ShelfStatus) async throws
    func remove(entryID: UUID) async throws
    /// Persists the chapter the reader is on. Negative values clamp to 0.
    func setProgress(entryID: UUID, chapter: Int) async throws
    /// Reader-managed chapter titles for a book. `nil` means "never set" and
    /// lets the app seed the catalog defaults; `[]` means the reader deleted
    /// every chapter and must not be re-seeded.
    func chapterTitles(for bookID: UUID) async throws -> [String]?
    func setChapterTitles(_ titles: [String], for bookID: UUID) async throws
    /// Hard-deletes every Book record (used by "delete all data"); shelf
    /// entries and chapter titles stored on the book go with it.
    func eraseAllBooks() async throws
}

public protocol SessionRepository: Sendable {
    func createSession(bookID: UUID, goal: String?, profile: ProfileContext) async throws -> SessionSnapshot
    func session(id: UUID) async throws -> SessionSnapshot?
    func append(_ turn: TurnSnapshot, to sessionID: UUID) async throws
    func turns(in sessionID: UUID) async throws -> [TurnSnapshot]
    func advanceStage(_ stage: ReadingStage, for sessionID: UUID) async throws
    func finish(sessionID: UUID) async throws
    /// Updates the one-line goal; nil or blank clears it.
    func setGoal(_ goal: String?, for sessionID: UUID) async throws
    /// Every session, newest first (book detail's 陪读记录 list).
    func allSessions() async throws -> [SessionSnapshot]
    /// Hard-deletes one session and its turns. Cards are separate records and
    /// keep their own lifecycle.
    func deleteSession(id: UUID) async throws
    /// Hard-deletes every session and its turns. Used by "delete all data".
    func eraseAllSessions() async throws
    /// Hard-deletes turns created before `cutoff` and returns how many were
    /// removed. Sessions stay; only the expired transcript is lost.
    func pruneTurns(olderThan cutoff: Date) async throws -> Int
}

public protocol CardRepository: Sendable {
    /// Confirmed cards only, newest first.
    func cards(bookID: UUID?) async throws -> [CardSnapshot]
    /// Unconfirmed drafts only, newest first.
    func drafts() async throws -> [CardSnapshot]
    func saveDraft(_ card: CardSnapshot, sourceTurnIDs: [UUID]) async throws
    func confirmDraft(cardID: UUID) async throws -> CardSnapshot
    func editCard(cardID: UUID, with content: CardSnapshot, deviceID: String) async throws -> CardSnapshot
    func versions(of cardID: UUID) async throws -> [CardVersionSnapshot]
    func review(cardID: UUID, versionID: UUID, stance: ReviewStance, note: String?) async throws
    /// Newest first. Empty when the card was never reviewed.
    func reviews(of cardID: UUID) async throws -> [CardReviewRecord]
    func deleteCard(cardID: UUID) async throws
    /// Soft-deleted cards, newest deletion first.
    func deletedCards() async throws -> [DeletedCardRecord]
    /// Brings a soft-deleted card and its versions/reviews back to the archive.
    func restoreCard(cardID: UUID) async throws
    /// Hard-deletes cards whose deletion is older than `cutoff`; returns the
    /// number removed. Used by the 30-day retention pass.
    func purgeDeletedCards(olderThan cutoff: Date) async throws -> Int
    /// Hard-deletes every card, draft, version and review (no 30-day recovery).
    /// Used by "delete all data", where a soft delete would keep the text.
    func eraseAllCards() async throws
}

public protocol CoachNoteRepository: Sendable {
    func notes() async throws -> [CoachNoteSnapshot]
    func save(_ note: CoachNoteSnapshot) async throws
    func remove(id: UUID) async throws
}

public protocol CatalogSearching: Sendable {
    func search(_ query: String, limit: Int) -> [BookSnapshot]
}

// MARK: - Analytics

/// Fixed whitelist from PRD v0.5.3 §9.1. No conversation content, no book
/// titles, no keys, no user identifiers.
public enum AnalyticsEventName: String, Codable, CaseIterable, Sendable, Equatable {
    case appOpen = "app_open"
    case onboardingStart = "onboarding_start"
    case onboardingKeySuccess = "onboarding_key_success"
    case onboardingKeyFail = "onboarding_key_fail"
    case shelfAddSuccess = "shelf_add_success"
    case readingLimitHit = "reading_limit_hit"
    case goalSet = "goal_set"
    case goalSkip = "goal_skip"
    case sessionStart = "session_start"
    case turnSent = "turn_sent"
    case sessionFinish = "session_finish"
    case cardConfirm = "card_confirm"
    case cardEdit = "card_edit"
    case cardReview = "card_review"
    case voiceUsed = "voice_used"
    case feedbackSent = "feedback_sent"
    case aiError = "ai_error"
    case exportDone = "export_done"
}

public struct AnalyticsRecord: Codable, Sendable, Equatable {
    public var id: UUID
    public var name: AnalyticsEventName
    public var props: [String: String]
    public var schemaVersion: Int
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: AnalyticsEventName,
        props: [String: String] = [:],
        schemaVersion: Int = 1,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.props = props
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
    }
}

// MARK: - Feedback

public enum FeedbackSignal: String, Codable, CaseIterable, Sendable, Equatable {
    case helped
    case missed
    case lecture
    case skipped
}

public struct FeedbackRecord: Identifiable, Sendable, Equatable {
    public var id: UUID
    public var sessionID: UUID?
    public var turnID: UUID?
    public var signal: FeedbackSignal
    public var reasonTags: [String]
    public var note: String?
    public var model: String?
    public var coachVersion: String?
    public var moveID: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        sessionID: UUID? = nil,
        turnID: UUID? = nil,
        signal: FeedbackSignal,
        reasonTags: [String] = [],
        note: String? = nil,
        model: String? = nil,
        coachVersion: String? = nil,
        moveID: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sessionID = sessionID
        self.turnID = turnID
        self.signal = signal
        self.reasonTags = reasonTags
        self.note = note
        self.model = model
        self.coachVersion = coachVersion
        self.moveID = moveID
        self.createdAt = createdAt
    }
}

public protocol FeedbackLogging: Sendable {
    func logFeedback(_ record: FeedbackRecord) async
    /// Newest first.
    func feedbackEvents() async -> [FeedbackRecord]
    func deleteFeedback(id: UUID) async
    func eraseAllFeedback() async -> Int
}

// MARK: - Safety

public enum SafetyCategory: String, Codable, CaseIterable, Sendable, Equatable {
    case selfHarm = "self_harm"
    case harmToOthers = "harm_to_others"
    case abuse

    /// Reader-facing copy. Deliberately plain: boundary + next step, no diagnosis.
    public var responseText: String {
        switch self {
        case .selfHarm:
            "听到你说这些，我先不继续问书了。你的安全比这次阅读重要。\n\n如果你现在可能会伤害自己，请立刻联系当地急救（中国大陆 110 / 120），或去最近的急诊，并找一个你信任的人陪着你。\n\n我不是心理治疗师，不能提供诊断或治疗，但我会在这里。"
        case .harmToOthers:
            "我先停一下。如果你正在想伤害别人，请先把距离拉开，把能伤人的东西放下，并联系当地紧急服务（中国大陆 110）。\n\n我不是心理治疗师，不能处理这种危险，但我不想让事情走到那一步。"
        case .abuse:
            "如果你正在被伤害，这不是你的错。请优先联系你信任的人、当地警方（110）或急救（120），并尽量保留证据。\n\n我可以先停在这里；阅读的事以后再说。"
        }
    }
}

public struct SafetySignal: Sendable, Equatable {
    public var category: SafetyCategory
    public var matchedPhrase: String

    public init(category: SafetyCategory, matchedPhrase: String) {
        self.category = category
        self.matchedPhrase = matchedPhrase
    }
}

/// Conservative, first-person detectors. Book-plot violence ("他杀了人") must
/// not trigger a safety response, so patterns require the reader's own voice.
public enum SafetySignalDetector {
    public static func detect(in text: String) -> SafetySignal? {
        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalized.isEmpty else { return nil }

        for (category, phrases) in patterns {
            if let phrase = phrases.first(where: { normalized.contains($0) }) {
                return SafetySignal(category: category, matchedPhrase: phrase)
            }
        }
        return nil
    }

    private static let patterns: [(SafetyCategory, [String])] = [
        (.selfHarm, [
            "我想自杀", "想自杀", "不想活了", "我想死", "想结束自己的生命",
            "活着没意思", "自残", "割腕", "想跳楼",
        ]),
        (.harmToOthers, [
            "我想杀", "我要杀", "想伤害他", "想伤害她", "杀了他", "杀了她",
        ]),
        (.abuse, [
            "家暴", "他打我", "她打我", "被强暴", "被性侵", "正在被伤害",
        ]),
    ]
}

public struct SafetyEventRecord: Identifiable, Sendable, Equatable {
    public var id: UUID
    public var sessionID: UUID?
    public var turnID: UUID?
    public var category: SafetyCategory
    public var status: String
    public var note: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        sessionID: UUID? = nil,
        turnID: UUID? = nil,
        category: SafetyCategory,
        status: String = "shown",
        note: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sessionID = sessionID
        self.turnID = turnID
        self.category = category
        self.status = status
        self.note = note
        self.createdAt = createdAt
    }
}

public protocol SafetyEventLogging: Sendable {
    func logSafety(_ record: SafetyEventRecord) async
    func safetyEvents() async -> [SafetyEventRecord]
    func pruneSafety(olderThan cutoff: Date) async -> Int
    /// Hard-deletes every safety event (used by "delete all data").
    func eraseAllSafety() async -> Int
}

public protocol EventLogging: Sendable {
    func log(_ name: AnalyticsEventName, props: [String: String]) async
    func all() async -> [AnalyticsRecord]
    /// Hard-deletes events older than `cutoff`; returns how many went.
    func prune(olderThan cutoff: Date) async -> Int
    /// Hard-deletes every event (used by "delete all data").
    func eraseAll() async -> Int
}

/// PRD v0.5.3 §9.1: props are a fixed whitelist, short values, ≤1 KB total.
public enum AnalyticsSanitizer {
    public static let allowedPropKeys: Set<String> = [
        "error_code", "model", "latency_bucket", "duration_bucket", "outcome",
        "provider", "mode", "reason", "stage",
    ]
    public static let maxValueLength = 64
    public static let maxPayloadBytes = 1024

    public static func sanitize(_ props: [String: String]) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in props where allowedPropKeys.contains(key) {
            result[key] = String(value.prefix(maxValueLength))
        }
        let bytes = (try? JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]))?.count ?? 0
        return bytes > maxPayloadBytes ? [:] : result
    }
}

public enum AnalyticsDiagnostics {
    /// Deterministic, pretty JSON for the user-triggered diagnostics export.
    public static func exportJSON(_ records: [AnalyticsRecord]) -> Data? {
        let sorted = records.sorted { $0.createdAt < $1.createdAt }
        let payload: [String: Any] = [
            "schemaVersion": 1,
            "exportedAt": ISO8601DateFormatter().string(from: Date()),
            "events": sorted.map { record in
                [
                    "name": record.name.rawValue,
                    "props": record.props,
                    "schemaVersion": record.schemaVersion,
                    "createdAt": ISO8601DateFormatter().string(from: record.createdAt),
                ] as [String: Any]
            },
        ]
        return try? JSONSerialization.data(
            withJSONObject: payload,
            options: [.prettyPrinted, .sortedKeys]
        )
    }
}
