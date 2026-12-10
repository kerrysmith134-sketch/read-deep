import Foundation

/// App-side `LLMClient` for the no-key demo path.
///
/// Not a coach: it reads the real coach-v1 prompt `CoachService` produced,
/// answers with a legal `CoachOutput` JSON, and streams the bytes in 30–60 ms
/// chunks. `CoachService` therefore runs its real JSON parse → guardrails →
/// one regeneration → safe fallback pipeline, exactly as with a real provider.
struct DemoCoachClient: LLMClient {
    var firstTokenDelay: ClosedRange<Double> = 0.15...0.25
    var chunkDelay: ClosedRange<Double> = 0.030...0.060

    func stream(_ request: ChatRequest) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        let prompt = request.messages.map(\.content).joined(separator: "\n")
        let output = DemoCoachScript.output(prompt: prompt)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let json = (try? encoder.encode(output))
            .flatMap { String(data: $0, encoding: .utf8) }

        // Local copies so the streaming task does not capture `self`.
        let firstDelay = firstTokenDelay
        let chunkPause = chunkDelay

        return AsyncThrowingStream { continuation in
            guard let json else {
                continuation.finish(
                    throwing: LLMError.invalidResponse("demo coach could not encode its output")
                )
                return
            }
            let task = Task {
                try? await Task.sleep(
                    nanoseconds: UInt64(Double.random(in: firstDelay) * 1_000_000_000)
                )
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
                    let step = Int.random(in: 6...14)
                    let end = json.index(index, offsetBy: step, limitedBy: json.endIndex) ?? json.endIndex
                    continuation.yield(.delta(String(json[index..<end])))
                    index = end
                    try? await Task.sleep(
                        nanoseconds: UInt64(Double.random(in: chunkPause) * 1_000_000_000)
                    )
                }
                continuation.yield(.usage(.estimated(input: prompt.count, output: max(json.count / 3, 1))))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
