import Foundation

// =============================================================================
// Reader cases — the reader's own learning loop (PRD feedback-learning-loop).
// One case = situation → coach move → how the reader reacted. Local only, and
// only feedback on what this reader confirmed.
// =============================================================================

public struct ReaderCase: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var turnID: UUID?
    public var sessionID: UUID?
    public var profile: GenreProfile
    public var stage: ReadingStage
    public var moveID: String
    public var signal: FeedbackSignal
    public var situation: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        turnID: UUID? = nil,
        sessionID: UUID? = nil,
        profile: GenreProfile,
        stage: ReadingStage,
        moveID: String,
        signal: FeedbackSignal,
        situation: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.turnID = turnID
        self.sessionID = sessionID
        self.profile = profile
        self.stage = stage
        self.moveID = moveID
        self.signal = signal
        self.situation = situation
        self.createdAt = createdAt
    }
}

public struct ReaderCaseBuilder: Sendable {
    public init() {}

    /// Builds a case from a turn's feedback. `nil` when the reader skipped the
    /// feedback — skipping is not a signal about the move.
    public func make(
        feedback: FeedbackRecord,
        profile: GenreProfile,
        stage: ReadingStage,
        moveID: String,
        userText: String
    ) -> ReaderCase? {
        guard feedback.signal != .skipped else { return nil }
        let move = moveID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !move.isEmpty else { return nil }
        let trimmed = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Collapse newline runs so a prompt block stays one line per case;
        // ordinary spaces inside the reader's words are kept as typed.
        let singleLine = trimmed.replacingOccurrences(
            of: "\\s*\\n\\s*",
            with: " ",
            options: .regularExpression
        ).replacingOccurrences(of: "\t", with: " ")
        let situation = String(singleLine.prefix(80))
        return ReaderCase(
            turnID: feedback.turnID,
            sessionID: feedback.sessionID,
            profile: profile,
            stage: stage,
            moveID: move,
            signal: feedback.signal,
            situation: situation,
            createdAt: feedback.createdAt
        )
    }
}

public struct ReaderCaseSelection: Sendable, Equatable {
    public var positives: [ReaderCase]
    public var negatives: [ReaderCase]

    public init(positives: [ReaderCase] = [], negatives: [ReaderCase] = []) {
        self.positives = positives
        self.negatives = negatives
    }

    public var isEmpty: Bool { positives.isEmpty && negatives.isEmpty }
}

public struct ReaderCaseRetriever: Sendable {
    public init() {}

    public func retrieve(
        for profile: GenreProfile,
        stage: ReadingStage,
        moveID: String,
        from cases: [ReaderCase],
        limit: Int = 2
    ) -> ReaderCaseSelection {
        let eligible = cases.filter {
            $0.profile == profile
                && $0.signal != .skipped
                && !$0.situation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        // One turn can be re-rated. Only its latest feedback describes the
        // reader's reaction; earlier ratings are superseded.
        var newestByTurn: [UUID: ReaderCase] = [:]
        for item in eligible {
            guard let turnID = item.turnID else { continue }
            if let existing = newestByTurn[turnID] {
                if item.createdAt >= existing.createdAt { newestByTurn[turnID] = item }
            } else {
                newestByTurn[turnID] = item
            }
        }
        let deduped = eligible.filter { item in
            guard let turnID = item.turnID else { return true }
            return newestByTurn[turnID]?.id == item.id
        }
        func ranked(_ list: [ReaderCase]) -> [ReaderCase] {
            let indexed = Array(list.enumerated())
            return indexed.sorted { lhs, rhs in
                let left = lhs.element.stage == stage ? 1 : 0
                let right = rhs.element.stage == stage ? 1 : 0
                if left != right { return left > right }
                let leftMove = lhs.element.moveID == moveID ? 1 : 0
                let rightMove = rhs.element.moveID == moveID ? 1 : 0
                if leftMove != rightMove { return leftMove > rightMove }
                if lhs.element.createdAt != rhs.element.createdAt {
                    return lhs.element.createdAt > rhs.element.createdAt
                }
                return lhs.offset < rhs.offset
            }.map(\.element)
        }
        let safeLimit = max(0, limit)
        let positives = ranked(deduped.filter { $0.signal == .helped }).prefix(safeLimit)
        let negatives = ranked(deduped.filter { $0.signal == .missed || $0.signal == .lecture }).prefix(safeLimit)
        return ReaderCaseSelection(positives: Array(positives), negatives: Array(negatives))
    }
}

/// Local storage for the reader's own cases. Cases are never uploaded.
public protocol ReaderCaseLogging: Sendable {
    func logReaderCase(_ readerCase: ReaderCase) async
    func readerCases() async -> [ReaderCase]
    func deleteReaderCase(id: UUID) async
    func eraseAllReaderCases() async -> Int
}


public enum ReaderCaseLimit {
    /// The local library is a working memory, not an archive. Keep the 200
    /// most recent cases; the rest age out silently.
    public static let maxStored = 200
}

/// Anti-echo guardrail (feedback-learning-loop §5): every fifth reader turn
/// deliberately runs without the library, so the coach never narrows to "what
/// worked before" only.
public enum ReaderCaseInjectionPolicy {
    public static let explorationEvery = 5

    public static func shouldExplore(userTurnCount: Int) -> Bool {
        userTurnCount > 0 && userTurnCount % explorationEvery == 0
    }

    public static func selection(_ selection: ReaderCaseSelection, userTurnCount: Int) -> ReaderCaseSelection {
        shouldExplore(userTurnCount: userTurnCount) ? ReaderCaseSelection() : selection
    }
}
