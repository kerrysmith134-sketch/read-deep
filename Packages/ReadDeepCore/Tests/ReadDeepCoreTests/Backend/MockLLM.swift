import Foundation

@testable import ReadDeepCore

/// Scripted LLM double: each `stream` call consumes one script and records the
/// request. Thread-safe because `LLMClient.stream` is synchronous.
final class MockLLM: LLMClient, @unchecked Sendable {
    struct Script {
        var chunks: [String]
        var error: LLMError?
        var usage: TokenUsage?

        init(chunks: [String], error: LLMError? = nil, usage: TokenUsage? = nil) {
            self.chunks = chunks
            self.error = error
            self.usage = usage
        }

        init(json: String) {
            self.init(chunks: [json])
        }
    }

    private let lock = NSLock()
    private var scripts: [Script]
    private var recorded: [ChatRequest] = []

    init(scripts: [Script]) {
        self.scripts = scripts
    }

    convenience init(json: String) {
        self.init(scripts: [Script(json: json)])
    }

    var requests: [ChatRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    var callCount: Int {
        requests.count
    }

    func stream(_ request: ChatRequest) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        lock.lock()
        recorded.append(request)
        let script = scripts.isEmpty ? Script(chunks: []) : scripts.removeFirst()
        lock.unlock()

        return AsyncThrowingStream { continuation in
            for chunk in script.chunks {
                continuation.yield(.delta(chunk))
            }
            if let usage = script.usage {
                continuation.yield(.usage(usage))
            }
            if let error = script.error {
                continuation.finish(throwing: error)
            } else {
                continuation.finish()
            }
        }
    }
}

enum CoachJSON {
    static func valid(
        profile: String = "literature",
        stage: String = "clarify",
        moveID: String = "uni_example",
        acknowledgment: String = "我听到你说的了。",
        question: String = "你能举一个具体的例子吗？",
        stop: Bool = false
    ) -> String {
        """
        {"profile":"\(profile)","stage":"\(stage)","move_id":"\(moveID)","acknowledgment":"\(acknowledgment)","question":"\(question)","stop":\(stop)}
        """
    }

    static func chunks(of text: String) -> MockLLM.Script {
        MockLLM.Script(chunks: text.map { String($0) })
    }
}
