import Foundation

/// Deterministic coach voice for the no-key demo path.
///
/// It reads the **real** coach-v1 prompt that `PromptAssembler` renders
/// (`[Profile] genre: …`, `[Methodology] 当前阶段：…` + `- <id>: <move>`,
/// `[Context] 用户：…`), so the reply is a legal `CoachOutput` for the exact
/// profile, stage and candidate the prompt carries. `CoachService` still runs
/// parse → guardrails → regeneration → fallback on top of it.
enum DemoCoachScript {
    static func output(prompt: String) -> CoachOutput {
        let genre = GenreProfile(
            rawValue: firstLine(startingWith: "genre: ", inSection: "Profile", prompt: prompt) ?? ""
        ) ?? .practical
        let currentStage = ReadingStage(
            rawValue: firstLine(startingWith: "当前阶段：", inSection: "Methodology", prompt: prompt) ?? ""
        ) ?? .retell
        let candidateIDs = candidateIDs(in: prompt)
        let moveID = candidateIDs.first ?? "uni_example"
        let stage = stage(forMoveID: moveID) ?? nextStage(after: currentStage)
        let echo = sanitizedEcho(lastUserLine(in: prompt))

        return CoachOutput(
            profile: genre,
            stage: stage,
            moveID: moveID,
            acknowledgment: acknowledgment(for: stage, echo: echo),
            question: question(for: stage),
            stop: false
        )
    }

    // MARK: - Prompt reading

    private static func firstLine(
        startingWith prefix: String,
        inSection section: String,
        prompt: String
    ) -> String? {
        var current = ""
        for rawLine in prompt.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                current = String(line.dropFirst().dropLast())
                continue
            }
            guard current == section, line.hasPrefix(prefix) else { continue }
            return String(line.dropFirst(prefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    /// Ids of the `- <id>: <move>` lines under `[Methodology]`, in order.
    private static func candidateIDs(in prompt: String) -> [String] {
        var inMethodology = false
        var ids: [String] = []
        for rawLine in prompt.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                inMethodology = line.hasPrefix("[Methodology]")
                continue
            }
            guard inMethodology, line.hasPrefix("- ") else { continue }
            let body = line.dropFirst(2)
            guard let separator = body.range(of: ": ") else { continue }
            ids.append(String(body[..<separator.lowerBound]))
        }
        return ids
    }

    private static func lastUserLine(in prompt: String) -> String {
        var current = ""
        var last = ""
        for rawLine in prompt.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                current = String(line.dropFirst().dropLast())
                continue
            }
            guard current == "Context", line.hasPrefix("用户：") else { continue }
            last = String(line.dropFirst("用户：".count))
        }
        return last
    }

    // MARK: - Stage of a candidate

    /// The move bank is the source of truth for a move's stage.
    private static let stageByMoveID: [String: ReadingStage] = {
        var map: [String: ReadingStage] = [:]
        for move in CoachMoveLibrary.builtIn().moves {
            guard let stage = ReadingStage(rawValue: move.stage) else { continue }
            map[move.id] = stage
        }
        return map
    }()

    private static func stage(forMoveID id: String) -> ReadingStage? {
        stageByMoveID[id]
    }

    private static func nextStage(after stage: ReadingStage) -> ReadingStage {
        ReadingStage.allCases.first { $0.order == stage.order + 1 } ?? .internalize
    }

    // MARK: - Voice

    /// Short quotable fragment of the reader's own words. Dropped when it would
    /// itself trip the guardrails (the acknowledgment is checked for banned
    /// book-metadata phrases).
    private static func sanitizedEcho(_ raw: String) -> String {
        let flat = raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !flat.isEmpty else { return "" }
        let lowered = flat.lowercased()
        let banned = [
            "作者认为", "作者想表达", "这一章", "这一节", "原文",
            "你已经理解了", "你已经正确理解",
        ]
        if banned.contains(where: { lowered.contains($0) }) { return "" }
        if lowered.range(of: #"第\s*[0-9]+\s*页"#, options: .regularExpression) != nil { return "" }
        return String(flat.prefix(18))
    }

    private static func acknowledgment(for stage: ReadingStage, echo: String) -> String {
        let quoted = echo.isEmpty ? "" : "「\(echo)」"
        switch stage {
        case .retell:
            return "我听到你说的了。\(quoted)这是你自己的说法，我先记着。"
        case .clarify:
            return "\(quoted)这个说法我还没完全接住，想再确认一下。"
        case .reason:
            return "你在给理由了，我先不替你收尾。"
        case .challenge:
            return "你已经把主张说出来了，我们把它推一推。"
        case .transfer:
            return "你把它挪到自己身上了，这一步不容易。"
        case .internalize:
            return "这次聊到这儿，我们把话收一收。"
        }
    }

    // MARK: - Question (always exactly one, never about book metadata)

    private static func question(for stage: ReadingStage) -> String {
        switch stage {
        case .retell:
            return "如果不用书里的说法，你会怎么把这件事讲给没读过的人？"
        case .clarify:
            return "你说的这个词，具体指的是什么？"
        case .reason:
            return "让你这么判断，最要紧的一条凭据是什么？"
        case .challenge:
            return "有没有一个反例，会让你改主意？"
        case .transfer:
            return "这件事，你会怎么用到自己身上？"
        case .internalize:
            return "如果要留一句话给三个月后的自己，你会写什么？"
        }
    }
}
