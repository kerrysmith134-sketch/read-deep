import Foundation

/// Faux coach voice for the demo. It only ever returns a legal `CoachOutput`
/// JSON object, so the UI can parse exactly what a real provider would send.
struct DemoCoachLLM: LLMClient {
    var firstTokenDelay: ClosedRange<Double> = 0.20...0.40
    var chunkDelay: ClosedRange<Double> = 0.028...0.060

    func stream(_ request: ChatRequest) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let systemText = request.messages.map(\.content).joined(separator: "\n")
                let output = DemoCoachScript.output(systemText: systemText)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
                guard let data = try? encoder.encode(output),
                      let json = String(data: data, encoding: .utf8) else {
                    continuation.finish(throwing: LLMError.invalidResponse("demo encode failed"))
                    return
                }

                try? await Task.sleep(nanoseconds: UInt64(Double.random(in: firstTokenDelay) * 1_000_000_000))
                if Task.isCancelled {
                    continuation.finish()
                    return
                }

                var index = json.startIndex
                while index < json.endIndex {
                    if Task.isCancelled {
                        continuation.finish()
                        return
                    }
                    let step = Int.random(in: 3...9)
                    let end = json.index(index, offsetBy: step, limitedBy: json.endIndex) ?? json.endIndex
                    continuation.yield(.delta(String(json[index..<end])))
                    index = end
                    let pause = Double.random(in: chunkDelay)
                    try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
                }
                continuation.yield(.usage(.estimated(input: 620, output: max(json.count / 3, 1))))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

// MARK: - Script

/// Reads the `[Demo*]` markers the demo prompt embeds. In a real build these
/// would come from the model; here they make the demo deterministic.
enum DemoCoachScript {
    static func output(systemText: String) -> CoachOutput {
        let stage = ReadingStage(rawValue: marker("[DemoStage]", in: systemText) ?? "") ?? .retell
        let profile = GenreProfile(rawValue: marker("[DemoProfile]", in: systemText) ?? "") ?? .practical
        let moveID = marker("[DemoMove]", in: systemText) ?? "demo.\(stage.rawValue).1"
        let echo = marker("[DemoEcho]", in: systemText) ?? ""

        return CoachOutput(
            profile: profile,
            stage: stage,
            moveID: moveID,
            acknowledgment: acknowledgment(for: stage, echo: echo),
            question: question(for: stage),
            stop: false
        )
    }

    private static func marker(_ key: String, in text: String) -> String? {
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(key) else { continue }
            return String(trimmed.dropFirst(key.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private static func acknowledgment(for stage: ReadingStage, echo: String) -> String {
        let quoted = echo.isEmpty ? "" : "「\(echo)」"
        switch stage {
        case .retell:
            return "我听到你说的了。\(quoted)是你自己的说法。"
        case .clarify:
            return "\(quoted)这句，我想抓住不放。"
        case .reason:
            return "你给了理由。我先不替你收尾。"
        case .challenge:
            return "你已经把它讲清楚了，再看看能不能被推一下。"
        case .transfer:
            return "你把它挪到书外了。"
        case .internalize:
            return "这次聊到这儿，差不多了。"
        }
    }

    private static func question(for stage: ReadingStage) -> String {
        switch stage {
        case .retell:
            return "如果不用书里的词，你会怎么向一个没读过的人解释它？"
        case .clarify:
            return "你说的这个词，具体指什么？举一个你身边的场景。"
        case .reason:
            return "你这么判断，最关键的那一条凭据是什么？"
        case .challenge:
            return "有没有一个反例，会让你改主意？"
        case .transfer:
            return "这件事，你会怎么用到自己身上？"
        case .internalize:
            return "如果要留一句话给三个月后的自己，你会写什么？"
        }
    }
}

// MARK: - Candidate moves

/// A tiny stand-in for `CoachMoveLibrary`, which is still a stub in this branch.
struct DemoMoveLibrary: Sendable {
    func candidates(for profile: ProfileContext, stage: ReadingStage, limit: Int = 5) -> [CoachMove] {
        let labelsByStage: [ReadingStage: [String]] = [
            .retell: ["用自己的话复述", "换一个人称再讲一遍", "先讲一个细节", "里外对照", "删掉术语再试"],
            .clarify: ["追问一个含糊词", "要求一个具体场景", "区分两个近义说法", "把范围缩小", "找出隐含前提"],
            .reason: ["要一条凭据", "问反例", "区分结论与理由", "换一个立场", "补一个可能的例外"],
            .challenge: ["请对方自证", "找一个反例", "换到陌生情境", "问边界条件", "请给出最弱的一环"],
            .transfer: ["挪到自己的事", "挪到别人身上", "放到三个月后", "找一个可做的动作", "问失败时会怎样"],
            .internalize: ["留一句话", "说出仍然不确定的", "讲给未来的自己", "指出改变的部分", "收束本次"]
        ]
        let labels = labelsByStage[stage] ?? ["继续追问"]
        return labels.prefix(max(limit, 1)).enumerated().map { index, label in
            CoachMove(
                id: "demo.\(stage.rawValue).\(index + 1)",
                genre: profile.genre.rawValue,
                stage: stage.rawValue,
                move: label,
                examples: []
            )
        }
    }

    func candidates(for profile: ProfileContext, stage: ReadingStage) -> [CoachMove] {
        candidates(for: profile, stage: stage, limit: 5)
    }
}
