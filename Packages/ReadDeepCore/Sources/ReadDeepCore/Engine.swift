import Foundation

// =============================================================================
// Domain engine surface — implemented by the backend agent.
//
// Every type here is part of the frozen v0.1 contract: keep the public
// signatures. Replace the `STUB` bodies with the real behaviour described in
// docs/04-METHODOLOGY.md §4 and docs/01-PRD.md §4.6.
// =============================================================================

// MARK: - Stage machine

/// Hidden six-stage state machine. Only adjacent or explicitly allowed
/// transitions are legal; an illegal suggestion keeps the current stage.
public struct StageMachine: Sendable {
    public init() {}

    /// Legal transitions for v0.1:
    /// - any stage may stay where it is;
    /// - forward one step and forward two steps (retell → clarify → reason …);
    /// - one step back (the reader revised their thinking);
    /// - any stage → internalize (the reader asked to wrap up).
    /// Nothing else, so the coach cannot ping-pong between 挑战 and 复述.
    public func canTransition(from current: ReadingStage, to proposed: ReadingStage) -> Bool {
        false // STUB
    }

    /// The stage to keep or adopt after validating a model suggestion.
    public func resolve(current: ReadingStage, proposed: ReadingStage) -> ReadingStage {
        current // STUB
    }
}

// MARK: - Guardrails

/// Content checks applied to every model output before it reaches the UI.
public struct Guardrails: Sendable {
    public init() {}

    /// Flag every violation:
    /// - empty / whitespace question;
    /// - more than one question mark, or two interrogatives joined by a
    ///   coordinator (并且 / 同时 / 以及 / 另外 / or / and) — heuristic only;
    /// - banned phrases: 作者认为 / 这一章 / 原文 / 第 X 页 / 你已经理解了 /
    ///   你已经正确理解 / 作者想表达;
    /// - profile mismatch with the context;
    /// - illegal stage transition (see StageMachine);
    /// - move id not in `candidates`;
    /// - empty acknowledgment;
    /// - question longer than 120 characters.
    public func inspect(
        _ output: CoachOutput,
        context: CoachContext,
        candidates: [CoachMove],
        stageMachine: StageMachine = StageMachine()
    ) -> GuardrailReport {
        GuardrailReport() // STUB
    }

    /// True when the question asks for exactly one cognitive task.
    public func isSingleQuestion(_ text: String) -> Bool {
        true // STUB
    }
}

// MARK: - Context builder

/// Builds the only context the model may see. Hard caps and a field whitelist:
/// no title, author, ISBN, chapter, or book text can enter here.
public struct ContextBuilder: Sendable {
    public var limits: ContextLimits

    public init(limits: ContextLimits = .default) {
        self.limits = limits
    }

    /// - keeps the last `limits.recentTurns` turns, in chronological order;
    /// - keeps the first `limits.authorizedCards` cards;
    /// - keeps the first `limits.coachNotes` enabled notes;
    /// - trims goal to its first line, max 120 characters.
    public func build(
        goal: String?,
        profile: ProfileContext,
        stage: ReadingStage,
        turns: [TurnSnapshot],
        cards: [CardSnapshot],
        notes: [CoachNoteSnapshot]
    ) -> CoachContext {
        CoachContext(profile: profile, stage: stage) // STUB
    }
}

// MARK: - Prompt assembly

/// Renders the six-section prompt. Deterministic: the same context and
/// candidates must always produce the same text and SHA-256.
public struct PromptAssembler: Sendable {
    public let version: String

    public init(version: String = "coach-v1") {
        self.version = version
    }

    /// Sections, in order: [System] [Profile] [Methodology] [Context] [Task]
    /// [Guard]. Uses 3–5 candidates (never more). Contains no book metadata.
    public func render(context: CoachContext, candidates: [CoachMove]) -> PromptBundle {
        PromptBundle(text: "", sha256: "", version: version) // STUB
    }
}

// MARK: - Coach pipeline

public protocol CoachResponding: Sendable {
    func respond(context: CoachContext, candidates: [CoachMove]) async throws -> CoachTurnResult
}

/// Candidate selection → prompt → stream → parse JSON → guardrails →
/// one regeneration → safe fallback. Implemented by backend.
public struct CoachService: CoachResponding {
    public let llm: any LLMClient
    public let model: String
    public let assembler: PromptAssembler
    public let guardrails: Guardrails
    public let stageMachine: StageMachine

    public init(
        llm: any LLMClient,
        model: String = "agnes-3.0-flash",
        assembler: PromptAssembler = PromptAssembler(),
        guardrails: Guardrails = Guardrails(),
        stageMachine: StageMachine = StageMachine()
    ) {
        self.llm = llm
        self.model = model
        self.assembler = assembler
        self.guardrails = guardrails
        self.stageMachine = stageMachine
    }

    public func respond(context: CoachContext, candidates: [CoachMove]) async throws -> CoachTurnResult {
        throw CoreError.notImplemented("CoachService.respond") // STUB
    }
}

// MARK: - Move library

/// Question-bank access. The bank ships as JSON generated from
/// docs/coach/question-bank.yaml (110 moves).
public struct CoachMoveLibrary: Sendable {
    public let moves: [CoachMove]

    public init(moves: [CoachMove]) {
        self.moves = moves
    }

    /// Moves legal for the profile/stage, filtered by the short tags and
    /// ordered deterministically. Returns at most 5.
    public func candidates(
        for profile: ProfileContext,
        stage: ReadingStage,
        limit: Int = 5
    ) -> [CoachMove] {
        [] // STUB
    }

    /// Number of moves for a genre, used by content tests.
    public func count(for genre: GenreProfile) -> Int {
        0 // STUB
    }

    /// Decodes the embedded coach-v1 bank (110 moves).
    public static func builtIn() -> CoachMoveLibrary {
        CoachMoveLibrary(moves: []) // STUB
    }
}

// MARK: - Card drafting

/// Validates AI-drafted card fields against the session turns.
public struct CardDraftValidator: Sendable {
    public init() {}

    /// - every `sourceTurnIDs` entry must belong to `sessionTurns` and be
    ///   `role == .user`, otherwise the field is dropped;
    /// - an empty text field is dropped;
    /// - the five accepted field keys are returned in canonical order;
    /// - text is never rewritten.
    public func validate(draft: CardDraftPayload, sessionTurns: [TurnSnapshot]) -> CardDraftValidation {
        CardDraftValidation(accepted: [], dropped: [], reasons: []) // STUB
    }

    /// SHA-256 of the canonical JSON of the five fields, used for CardVersion
    /// content hashing and conflict detection.
    public func contentHash(of card: CardSnapshot) -> String {
        "" // STUB
    }
}

// MARK: - Catalog search

/// Ranking: exact title/alias > prefix > pinyin full > pinyin initials >
/// hot score. Case/punctuation normalized. Empty query returns hot books.
public struct SearchRanker: Sendable {
    public init() {}

    public func rank(_ books: [BookSnapshot], query: String, limit: Int = 20) -> [BookSnapshot] {
        [] // STUB
    }
}

// MARK: - HTTP error mapping

public enum LLMHTTPErrorMapper {
    /// 401 → unauthorized; 402 → insufficientBalance; 429 → rateLimited;
    /// 5xx → server; other codes → nil.
    public static func map(statusCode: Int) -> LLMError? {
        nil // STUB
    }
}
