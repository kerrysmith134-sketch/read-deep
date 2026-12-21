import Foundation

// =============================================================================
// Domain engine surface — implemented by the backend agent.
//
// Every type here is part of the frozen v0.1 contract: keep the public
// signatures. Behaviour follows docs/04-METHODOLOGY.md §4 and
// docs/01-PRD.md §4.6, and SPEC-v0.1.md §3.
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
        if current == proposed { return true }
        // 内化是终点：允许任何阶段收束到它，但它不再回到任何阶段。
        if current == .internalize { return false }
        if proposed == .internalize { return true }
        let delta = proposed.order - current.order
        return delta == 1 || delta == 2 || delta == -1
    }

    /// The stage to keep or adopt after validating a model suggestion.
    public func resolve(current: ReadingStage, proposed: ReadingStage) -> ReadingStage {
        canTransition(from: current, to: proposed) ? proposed : current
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
        var violations: [GuardrailViolation] = []
        var details: [String] = []

        func add(_ violation: GuardrailViolation, _ detail: String) {
            guard !violations.contains(violation) else { return }
            violations.append(violation)
            details.append(detail)
        }

        let checksQuestion = !output.stop
        if checksQuestion {
            if Self.trimmed(output.question).isEmpty {
                add(.emptyQuestion, "追问为空。")
            }
            if Self.asksMultipleQuestions(output.question) {
                add(.multipleQuestions, "追问里同时出现了不止一个问题。")
            }
            if Self.containsBannedPhrase(output.question) || Self.containsBannedPhrase(output.acknowledgment) {
                add(.bannedPhrase, "出现了书籍元信息或越界措辞（如作者认为/这一章/原文/页码）。")
            }
        }

        if output.profile != context.profile.genre {
            add(.profileMismatch, "输出 profile 与当前阅读类型不一致。")
        }
        if !stageMachine.canTransition(from: context.stage, to: output.stage) {
            add(
                .illegalStageTransition,
                "阶段从 \(context.stage.rawValue) 跳到 \(output.stage.rawValue) 不合法。"
            )
        }
        if !candidates.contains(where: { $0.id == output.moveID }) {
            add(.moveNotInCandidates, "招式 \(output.moveID) 不在候选里。")
        }

        if checksQuestion {
            if Self.trimmed(output.acknowledgment).isEmpty {
                add(.missingAcknowledgment, "缺少对用户上一句的回应。")
            }
            if output.question.count > 120 {
                add(.questionTooLong, "追问超过 120 个字符。")
            }
        }

        return GuardrailReport(violations: violations, details: details)
    }

    /// True when the question asks for exactly one cognitive task.
    public func isSingleQuestion(_ text: String) -> Bool {
        let trimmed = Self.trimmed(text)
        return !trimmed.isEmpty && !Self.asksMultipleQuestions(trimmed)
    }

    // MARK: - Heuristics

    private static let coordinators = ["并且", "同时", "以及", "另外", "还有", "and", "or"]
    private static let interrogatives = ["什么", "为什么", "怎么", "如何", "哪", "是否", "多少", "吗"]
    private static let bannedPhrases = [
        "作者认为", "作者想表达", "这一章", "这一节", "原文",
        "你已经理解了", "你已经正确理解",
    ]

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func asksMultipleQuestions(_ text: String) -> Bool {
        let marks = text.reduce(into: 0) { count, character in
            if character == "?" || character == "？" { count += 1 }
        }
        if marks > 1 { return true }

        let lowered = text.lowercased()
        let hasCoordinator = coordinators.contains { lowered.contains($0) }
        guard hasCoordinator else { return false }
        let interrogativeCount = interrogatives.filter { lowered.contains($0) }.count
        return interrogativeCount >= 2
    }

    private static func containsBannedPhrase(_ text: String) -> Bool {
        let lowered = text.lowercased()
        if bannedPhrases.contains(where: { lowered.contains($0) }) { return true }
        // NSRegularExpression keeps \d limited to decimal digits; String.range(of:)
        // would also match chinese numerals (第XII页 is not a page reference).
        guard let regex = try? NSRegularExpression(pattern: #"第\s*[0-9]+\s*页"#) else { return false }
        let fullRange = NSRange(lowered.startIndex..<lowered.endIndex, in: lowered)
        return regex.firstMatch(in: lowered, range: fullRange) != nil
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
        notes: [CoachNoteSnapshot],
        readerCases: ReaderCaseSelection = ReaderCaseSelection(),
        repair: RepairRequest? = nil
    ) -> CoachContext {
        let trimmedGoal: String? = {
            guard let goal else { return nil }
            let firstLine = goal.split(
                separator: "\n",
                maxSplits: 1,
                omittingEmptySubsequences: false
            ).first.map(String.init) ?? ""
            let trimmed = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return String(trimmed.prefix(120))
        }()

        let recentTurns = Array(turns.suffix(max(0, limits.recentTurns)))
        let authorizedCards = Array(cards.prefix(max(0, limits.authorizedCards)))
        let coachNotes = Array(notes.filter(\.enabled).prefix(max(0, limits.coachNotes)))

        return CoachContext(
            goal: trimmedGoal,
            profile: profile,
            stage: stage,
            recentTurns: recentTurns,
            authorizedCards: authorizedCards,
            coachNotes: coachNotes,
            readerCases: readerCases,
            repair: repair
        )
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
        let profile = context.profile
        let guidance = CoachPromptContent.guidance(for: profile.genre)
        var lines: [String] = []

        lines.append("[System]")
        lines.append(CoachPromptContent.systemBody)
        lines.append("")

        lines.append("[Profile]")
        lines.append("genre: \(profile.genre.rawValue)")
        if let subgenre = profile.subgenre {
            lines.append("subgenre: \(subgenre)")
        }
        if let mode = profile.mode {
            lines.append("mode: \(mode.rawValue)")
        }
        if let secondary = profile.secondaryLens {
            lines.append("secondaryLens: \(secondary.rawValue)")
        }
        lines.append("证据标准：\(guidance.evidence)")
        lines.append("禁止：\(guidance.forbidden)")
        lines.append("核心问题：\(guidance.core)")
        lines.append("")

        lines.append("[Methodology]")
        lines.append("当前阶段：\(context.stage.rawValue)")
        lines.append("允许的招式（只选一个）：")
        for move in candidates.prefix(5) {
            lines.append("- \(move.id): \(move.move)")
        }
        lines.append("")

        lines.append("[Context]")
        if let goal = context.goal {
            lines.append("本次目标：\(goal)")
        }
        if !context.recentTurns.isEmpty {
            lines.append("最近轮次：")
            for turn in context.recentTurns {
                let prefix = turn.role == .user ? "用户：" : "陪读："
                lines.append("\(prefix)\(turn.content)")
            }
        }
        if !context.authorizedCards.isEmpty {
            lines.append("授权旧卡：")
            for card in context.authorizedCards.prefix(3) {
                lines.append("- \(card.title)｜\(card.judgment)")
            }
        }
        if !context.coachNotes.isEmpty {
            lines.append("陪读偏好：")
            for note in context.coachNotes.prefix(3) {
                lines.append("- \(note.text)")
            }
        }
        if !context.readerCases.isEmpty {
            lines.append("这个读者过去类似情境（是偏好，不是事实）：")
            for item in context.readerCases.positives.prefix(2) {
                lines.append("+ 当他说「\(item.situation)」时，你用了 \(item.moveID)；他说：帮到了。")
            }
            for item in context.readerCases.negatives.prefix(2) {
                let label = item.signal == .lecture ? "太像讲课" : "没接住"
                lines.append("- 当他说「\(item.situation)」时，你用了 \(item.moveID)；他说：\(label)。")
            }
        }
        if let repair = context.repair {
            let label = repair.signal == .lecture ? "太像讲课" : "没接住"
            lines.append("上一轮反馈：\(label)（你刚用了 \(repair.previousMoveID)）。")
            let admission = repair.signal == .lecture ? "刚才太像讲课，换一个。" : "刚才那句没接住，换一个。"
            lines.append("先简短承认「\(admission)」，然后换一个不同的招式；不要重复 \(repair.previousMoveID)。")
        }
        lines.append("")

        lines.append("[Task]")
        lines.append("从允许的招式里选定一个，只输出 JSON，不要解释：")
        lines.append(
            "{\"profile\": \"<genre>\", \"stage\": \"<stage>\", \"move_id\": \"<候选 id>\", "
                + "\"acknowledgment\": \"<一句话接住用户上一句>\", "
                + "\"question\": \"<一个问题，不超过 120 字>\", \"stop\": false}"
        )
        lines.append("")

        lines.append("[Guard]")
        for rule in CoachPromptContent.guardRules {
            lines.append("- \(rule)")
        }

        let text = lines.joined(separator: "\n")
        return PromptBundle(text: text, sha256: Hashing.sha256Hex(text), version: version)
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
        guard !candidates.isEmpty else {
            throw CoreError.invalidContext("no candidates")
        }
        let bundle = assembler.render(context: context, candidates: candidates)
        let candidateMoveIDs = Array(candidates.prefix(5)).map(\.id)

        switch try await attempt(prompt: bundle.text, context: context, candidates: candidates) {
        case .success(let output):
            return CoachTurnResult(
                output: output,
                promptVersion: bundle.version,
                candidateMoveIDs: candidateMoveIDs
            )
        case .failure(let reasons):
            let correction = bundle.text
                + "\n[Correction]\n上一次输出不对：\(reasons.joined(separator: "；"))。只输出合法 JSON。"
            switch try await attempt(prompt: correction, context: context, candidates: candidates) {
            case .success(let output):
                return CoachTurnResult(
                    output: output,
                    promptVersion: bundle.version,
                    candidateMoveIDs: candidateMoveIDs,
                    regenerated: true
                )
            case .failure:
                let safe = CoachOutput(
                    profile: context.profile.genre,
                    stage: context.stage,
                    moveID: "uni_example",
                    acknowledgment: "我听到你说的了。",
                    question: "你能举一个具体的例子吗？",
                    stop: false
                )
                return CoachTurnResult(
                    output: safe,
                    promptVersion: bundle.version,
                    candidateMoveIDs: candidateMoveIDs,
                    regenerated: true,
                    usedSafeFallback: true
                )
            }
        }
    }

    private enum Attempt {
        case success(CoachOutput)
        case failure([String])
    }

    private func attempt(
        prompt: String,
        context: CoachContext,
        candidates: [CoachMove]
    ) async throws -> Attempt {
        let request = ChatRequest(
            model: model,
            messages: [ChatMessage(role: .system, content: prompt)],
            maxTokens: 300,
            jsonMode: true
        )

        var buffer = ""
        for try await event in llm.stream(request) {
            if case .delta(let delta) = event {
                buffer += delta
            }
        }

        guard let json = Self.extractJSONObject(from: buffer) else {
            return .failure(["返回内容里没有 JSON 对象"])
        }
        let output: CoachOutput
        do {
            output = try JSONDecoder().decode(CoachOutput.self, from: Data(json.utf8))
        } catch {
            return .failure(["JSON 解析失败：\(error.localizedDescription)"])
        }

        let report = guardrails.inspect(
            output,
            context: context,
            candidates: candidates,
            stageMachine: stageMachine
        )
        return report.isClean ? .success(output) : .failure(report.details)
    }

    /// Drops markdown fence lines, then slices from the first `{` to the last `}`.
    private static func extractJSONObject(from text: String) -> String? {
        let unfenced = text
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("```") }
            .joined(separator: "\n")
        guard let start = unfenced.firstIndex(of: "{"),
              let end = unfenced.lastIndex(of: "}"),
              start < end
        else {
            return nil
        }
        return String(unfenced[start...end])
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
        let filtered = moves.filter { move in
            guard move.stage == stage.rawValue else { return false }
            guard Self.genreMatches(move.genre, profile.genre) else { return false }
            if let subgenre = profile.subgenre {
                if let moveSubgenre = move.subgenre,
                   moveSubgenre != "any",
                   moveSubgenre != subgenre {
                    return false
                }
            }
            if let mode = profile.mode {
                if let moveMode = move.mode,
                   moveMode != "any",
                   moveMode != mode.rawValue {
                    return false
                }
            }
            return true
        }

        let ordered = filtered.sorted { lhs, rhs in
            let leftOrder = ReadingStage(rawValue: lhs.stage)?.order ?? Int.max
            let rightOrder = ReadingStage(rawValue: rhs.stage)?.order ?? Int.max
            if leftOrder != rightOrder { return leftOrder < rightOrder }
            return lhs.id < rhs.id
        }
        guard limit > 0 else { return [] }
        return Array(ordered.prefix(limit))
    }

    /// Number of moves for a genre, used by content tests.
    public func count(for genre: GenreProfile) -> Int {
        moves.filter { Self.genreMatches($0.genre, genre) }.count
    }

    /// Decodes the embedded coach-v1 bank (110 moves).
    public static func builtIn() -> CoachMoveLibrary {
        guard let data = CoachMoveAssets.json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([CoachMove].self, from: data)
        else {
            return CoachMoveLibrary(moves: [])
        }
        return CoachMoveLibrary(moves: decoded)
    }

    private static func genreMatches(_ moveGenre: String, _ genre: GenreProfile) -> Bool {
        moveGenre == "any" || moveGenre == genre.rawValue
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
        let userTurnIDs = Set(sessionTurns.filter { $0.role == .user }.map(\.id))
        var accepted: [CardDraftField] = []
        var dropped: [CardDraftField] = []
        var reasons: [String] = []
        var acceptedKeys: Set<CardFieldKey> = []

        for field in draft.fields {
            guard !field.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                dropped.append(field)
                reasons.append("empty:\(field.key.rawValue)")
                continue
            }
            guard !field.sourceTurnIDs.isEmpty else {
                dropped.append(field)
                reasons.append("no_source:\(field.key.rawValue)")
                continue
            }
            guard field.sourceTurnIDs.allSatisfy({ userTurnIDs.contains($0) }) else {
                dropped.append(field)
                reasons.append("invalid_source:\(field.key.rawValue)")
                continue
            }
            guard !acceptedKeys.contains(field.key) else {
                dropped.append(field)
                reasons.append("duplicate:\(field.key.rawValue)")
                continue
            }
            acceptedKeys.insert(field.key)
            accepted.append(field)
        }

        let canonicalOrder = Dictionary(
            uniqueKeysWithValues: CardFieldKey.allCases.enumerated().map { ($1, $0) }
        )
        accepted.sort { left, right in
            (canonicalOrder[left.key] ?? 0) < (canonicalOrder[right.key] ?? 0)
        }

        return CardDraftValidation(accepted: accepted, dropped: dropped, reasons: reasons)
    }

    /// SHA-256 of the canonical JSON of the five fields, used for CardVersion
    /// content hashing and conflict detection.
    public func contentHash(of card: CardSnapshot) -> String {
        let encoder = JSONEncoder()
        func encode(_ value: String) -> String {
            guard let data = try? encoder.encode(value),
                  let json = String(data: data, encoding: .utf8)
            else {
                return "\"\""
            }
            return json
        }
        let canonical = "{\"expression\":\(encode(card.expression)),"
            + "\"judgment\":\(encode(card.judgment)),"
            + "\"evidence\":\(encode(card.evidence)),"
            + "\"openQuestion\":\(encode(card.openQuestion)),"
            + "\"transfer\":\(encode(card.transfer))}"
        return Hashing.sha256Hex(canonical)
    }
}

// MARK: - Catalog search

/// Ranking: exact title/alias > prefix > pinyin full > pinyin initials >
/// hot score. Case/punctuation normalized. Empty query returns hot books.
public struct SearchRanker: Sendable {
    public init() {}

    public func rank(_ books: [BookSnapshot], query: String, limit: Int = 20) -> [BookSnapshot] {
        guard limit > 0 else { return [] }
        let normalizedQuery = Self.normalize(query)

        if normalizedQuery.isEmpty {
            let hot = books.sorted { lhs, rhs in
                if lhs.hotScore != rhs.hotScore { return lhs.hotScore > rhs.hotScore }
                if lhs.title != rhs.title { return lhs.title < rhs.title }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            return Array(hot.prefix(limit))
        }

        let matches: [(book: BookSnapshot, tier: Int)] = books.compactMap { book in
            guard let tier = Self.tier(of: book, query: normalizedQuery) else { return nil }
            return (book, tier)
        }

        let ordered = matches.sorted { lhs, rhs in
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            if lhs.book.hotScore != rhs.book.hotScore { return lhs.book.hotScore > rhs.book.hotScore }
            if lhs.book.title != rhs.book.title { return lhs.book.title < rhs.book.title }
            return lhs.book.id.uuidString < rhs.book.id.uuidString
        }
        return Array(ordered.prefix(limit).map(\.book))
    }

    /// 0 exact title · 1 title prefix · 2 pinyin prefix · 3 initials prefix ·
    /// 4 title contains; nil when nothing matches.
    private static func tier(of book: BookSnapshot, query: String) -> Int? {
        let title = normalize(book.title)
        if title == query { return 0 }
        if title.hasPrefix(query) { return 1 }
        if let pinyin = book.pinyin.map(normalize), pinyin.hasPrefix(query) { return 2 }
        if let initials = book.pinyinInitials.map(normalize), initials.hasPrefix(query) { return 3 }
        if title.contains(query) { return 4 }
        return nil
    }

    private static let stripped: Set<Character> = Set(
        "，。、·：:；;！!？?（）()【】[]《》<>\"'“”‘’".map { $0 }
    )

    private static func normalize(_ text: String) -> String {
        String(text.lowercased().filter { character in
            !character.isWhitespace && !stripped.contains(character)
        })
    }
}

// MARK: - HTTP error mapping

public enum LLMHTTPErrorMapper {
    /// 401 → unauthorized; 402 → insufficientBalance; 429 → rateLimited;
    /// 5xx → server; other codes → nil.
    public static func map(statusCode: Int) -> LLMError? {
        switch statusCode {
        case 401: .unauthorized
        case 402: .insufficientBalance
        case 429: .rateLimited
        case 500...599: .server(status: statusCode)
        default: nil
        }
    }
}
