import Foundation

/// Streaming surface the session screen uses. A real `CoachService` could add
/// this later; the App only needs it for the typed-out demo reply.
enum CoachStreamEvent: Sendable, Equatable {
    case progress(String)
    case finished(CoachTurnResult)
}

protocol StreamingCoach: Sendable {
    func stream(context: CoachContext, candidates: [CoachMove]) -> AsyncThrowingStream<CoachStreamEvent, Error>
}

/// Demo replacement for `CoachService` (a stub in this branch). It follows the
/// same pipeline shape: candidates → prompt → stream → JSON parse → safe
/// fallback, but never surfaces a provider error to the reader.
struct DemoCoachService: CoachResponding, StreamingCoach {
    let llm: any LLMClient
    let model: String
    let library: DemoMoveLibrary

    init(
        llm: any LLMClient = DemoCoachLLM(),
        model: String = "agnes-3.0-flash",
        library: DemoMoveLibrary = DemoMoveLibrary()
    ) {
        self.llm = llm
        self.model = model
        self.library = library
    }

    func respond(context: CoachContext, candidates: [CoachMove]) async throws -> CoachTurnResult {
        var result: CoachTurnResult?
        for try await event in stream(context: context, candidates: candidates) {
            if case .finished(let finished) = event { result = finished }
        }
        guard let result else {
            throw CoreError.invalidContext("demo coach produced no result")
        }
        return result
    }

    func stream(context: CoachContext, candidates: [CoachMove]) -> AsyncThrowingStream<CoachStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let responseStage = DemoPacing.next(after: context.stage)
                let moves = candidates.isEmpty
                    ? library.candidates(for: context.profile, stage: responseStage)
                    : Array(candidates.prefix(5))
                let echo = Self.echo(from: context.recentTurns)
                let prompt = Self.prompt(
                    context: context,
                    candidates: moves,
                    responseStage: responseStage,
                    echo: echo
                )
                let request = ChatRequest(
                    model: model,
                    messages: [ChatMessage(role: .system, content: prompt)],
                    maxTokens: 300,
                    jsonMode: true
                )

                var raw = ""
                do {
                    for try await event in llm.stream(request) {
                        if case .delta(let delta) = event {
                            raw += delta
                            continuation.yield(.progress(raw))
                        }
                    }
                    let output = Self.decode(raw) ?? Self.fallback(
                        context: context,
                        stage: responseStage,
                        moveID: moves.first?.id ?? "demo.\(responseStage.rawValue).1"
                    )
                    continuation.yield(.finished(CoachTurnResult(
                        output: output,
                        promptVersion: "coach-v1-demo",
                        candidateMoveIDs: moves.map(\.id)
                    )))
                } catch {
                    let output = Self.fallback(
                        context: context,
                        stage: responseStage,
                        moveID: moves.first?.id ?? "demo.\(responseStage.rawValue).1"
                    )
                    continuation.yield(.finished(CoachTurnResult(
                        output: output,
                        promptVersion: "coach-v1-demo",
                        candidateMoveIDs: moves.map(\.id),
                        usedSafeFallback: true
                    )))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Prompt

    static func prompt(
        context: CoachContext,
        candidates: [CoachMove],
        responseStage: ReadingStage,
        echo: String
    ) -> String {
        var lines: [String] = []
        lines.append("[System]")
        lines.append("你是读透的陪读教练。你不看书的原文，也不替读者总结。")
        lines.append("[Profile]")
        lines.append("genre: \(context.profile.genre.rawValue)")
        if let subgenre = context.profile.subgenre { lines.append("subgenre: \(subgenre)") }
        if let mode = context.profile.mode { lines.append("mode: \(mode.rawValue)") }
        lines.append("[Methodology]")
        lines.append("当前阶段：\(context.stage.rawValue)")
        for move in candidates.prefix(5) {
            lines.append("- \(move.id): \(move.move)")
        }
        lines.append("[Context]")
        if let goal = context.goal, !goal.isEmpty {
            lines.append("目标：\(goal)")
        }
        for turn in context.recentTurns {
            let prefix = turn.role == .user ? "用户：" : "陪读："
            lines.append(prefix + turn.content.replacingOccurrences(of: "\n", with: " "))
        }
        for card in context.authorizedCards.prefix(3) {
            lines.append("旧卡：\(card.displayTitle)｜\(card.judgment)")
        }
        for note in context.coachNotes.filter({ $0.enabled }).prefix(3) {
            lines.append("偏好：\(note.text)")
        }
        lines.append("[Task]")
        lines.append("只输出一个 JSON 对象，键固定为 \"profile\"、\"stage\"、\"move_id\"、\"acknowledgment\"、\"question\"、\"stop\"。")
        lines.append("[Guard]")
        lines.append("只问一个问题；不提书名、作者、章节、原文或页码；不替用户总结；用户说停就停。")
        lines.append("[DemoStage] \(responseStage.rawValue)")
        lines.append("[DemoProfile] \(context.profile.genre.rawValue)")
        let primaryMoveID = candidates.first?.id ?? "demo.\(responseStage.rawValue).1"
        lines.append("[DemoMove] \(primaryMoveID)")
        lines.append("[DemoEcho] \(echo)")
        return lines.joined(separator: "\n")
    }

    /// A short, quotable fragment of the reader's own words.
    static func echo(from turns: [TurnSnapshot]) -> String {
        guard let last = turns.last(where: { $0.role == .user }) else { return "" }
        let flat = last.content
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if flat.count <= 18 { return flat }
        return String(flat.prefix(18))
    }

    // MARK: Parse

    static func decode(_ raw: String) -> CoachOutput? {
        guard let start = raw.firstIndex(of: "{"),
              let end = raw.lastIndex(of: "}"),
              start < end else { return nil }
        let json = String(raw[start...end])
        return try? JSONDecoder().decode(CoachOutput.self, from: Data(json.utf8))
    }

    static func fallback(context: CoachContext, stage: ReadingStage, moveID: String) -> CoachOutput {
        let prompt = "[DemoStage] \(stage.rawValue)\n[DemoProfile] \(context.profile.genre.rawValue)\n[DemoMove] \(moveID)"
        return DemoCoachScript.output(systemText: prompt)
    }
}

// MARK: - Pacing

/// The demo walks the six stages one step per reader turn so the capsule moves.
enum DemoPacing {
    static func next(after stage: ReadingStage) -> ReadingStage {
        switch stage {
        case .retell: .clarify
        case .clarify: .reason
        case .reason: .challenge
        case .challenge: .transfer
        case .transfer: .internalize
        case .internalize: .internalize
        }
    }
}
