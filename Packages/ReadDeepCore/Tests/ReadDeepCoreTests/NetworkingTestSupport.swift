import Foundation
import Security
import Testing
@testable import ReadDeepCore

// =============================================================================
// v0.2 networking fixtures — SPEC-v0.2.md §2.
//
// Nothing here touches the network: every "server" is a scripted in-process
// stream, and chunk boundaries are chosen by the test, not by URLSession.
// =============================================================================

// MARK: - Recording

/// Records what the client did to the transport. An actor because `stream(_:)`
/// is synchronous and the producing task lives in a different isolation domain.
actor FakeTransportRecorder {
    private(set) var requests: [URLRequest] = []
    private(set) var producerCancelled = false
    private(set) var bytesYielded = 0

    var lastRequest: URLRequest? { requests.last }

    func record(_ request: URLRequest) {
        requests.append(request)
    }

    func noteBytesYielded() {
        bytesYielded += 1
    }

    func noteProducerCancelled() {
        producerCancelled = true
    }
}

// MARK: - Scripted transport

/// One scripted exchange. `events` are yielded verbatim so a test can split an
/// SSE line at any byte offset; `hangsAfterEvents` keeps the stream open after
/// the script so cancellation can be observed.
struct FakeTransportScript: Sendable {
    var events: [TransportEvent] = []
    var error: (any Error & Sendable)?
    var hangsAfterEvents = false

    init(
        events: [TransportEvent] = [],
        error: (any Error & Sendable)? = nil,
        hangsAfterEvents: Bool = false
    ) {
        self.events = events
        self.error = error
        self.hangsAfterEvents = hangsAfterEvents
    }
}

struct FakeTransport: LLMTransport {
    let recorder: FakeTransportRecorder
    let script: FakeTransportScript

    init(script: FakeTransportScript, recorder: FakeTransportRecorder = FakeTransportRecorder()) {
        self.script = script
        self.recorder = recorder
    }

    init(
        events: [TransportEvent] = [],
        error: (any Error & Sendable)? = nil,
        hangsAfterEvents: Bool = false,
        recorder: FakeTransportRecorder = FakeTransportRecorder()
    ) {
        self.init(
            script: FakeTransportScript(
                events: events,
                error: error,
                hangsAfterEvents: hangsAfterEvents
            ),
            recorder: recorder
        )
    }

    func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error> {
        let recorder = self.recorder
        let script = self.script
        return AsyncThrowingStream { continuation in
            let producer = Task {
                await recorder.record(request)
                for event in script.events {
                    if Task.isCancelled { break }
                    if case .bytes = event {
                        await recorder.noteBytesYielded()
                    }
                    continuation.yield(event)
                }
                if script.hangsAfterEvents {
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 1_000_000)
                    }
                    await recorder.noteProducerCancelled()
                    continuation.finish()
                    return
                }
                if let error = script.error {
                    continuation.finish(throwing: error)
                } else {
                    continuation.finish()
                }
            }
            continuation.onTermination = { _ in
                producer.cancel()
            }
        }
    }
}

// MARK: - SSE / OpenAI chunk fixtures

func jsonEscaped(_ text: String) -> String {
    var escaped = ""
    for character in text {
        switch character {
        case "\"": escaped += "\\\""
        case "\\": escaped += "\\\\"
        case "\n": escaped += "\\n"
        case "\r": escaped += "\\r"
        case "\t": escaped += "\\t"
        default: escaped.append(character)
        }
    }
    return escaped
}

/// `{"choices":[{"delta":{"content":"…"}}]}` — the shape §2.1.4 decodes.
func deltaChunk(_ content: String) -> String {
    #"{"choices":[{"delta":{"content":"\#(jsonEscaped(content))"}}]}"#
}

/// `{"choices":[{"delta":{"role":"assistant"}}]}` — no content, must be skipped.
let roleOnlyChunk = #"{"choices":[{"delta":{"role":"assistant"}}]}"#

/// `{"choices":[{"delta":{"content":null}}]}` — content is not a String.
let nullContentChunk = #"{"choices":[{"delta":{"content":null}}]}"#

/// `{"choices":[{"delta":{"content":123}}]}` — content is a number.
let numberContentChunk = #"{"choices":[{"delta":{"content":123}}]}"#

func usageChunk(prompt: Int, completion: Int) -> String {
    #"{"choices":[],"usage":{"prompt_tokens":\#(prompt),"completion_tokens":\#(completion)}}"#
}

/// SSE bytes for a payload list, one `data:` line each, blank-line separated.
func sseData(_ payloads: [String]) -> Data {
    Data(payloads.map { "data: \($0)\n" }.joined().utf8)
}

/// A full SSE block including the terminating blank line.
func sseBlock(_ payloads: [String]) -> Data {
    Data(sseData(payloads))
}

// MARK: - Requests

func chatRequest(
    model: String = "deepseek-chat",
    jsonMode: Bool = true,
    temperature: Double = 0.7,
    maxTokens: Int = 128
) -> ChatRequest {
    ChatRequest(
        model: model,
        messages: [
            ChatMessage(role: .system, content: "你是陪读，只问一个问题。"),
            ChatMessage(role: .user, content: "我读到主角离开家那一段。"),
        ],
        temperature: temperature,
        maxTokens: maxTokens,
        jsonMode: jsonMode
    )
}

enum RequestFixtureError: Error {
    case missingBody
    case bodyIsNotJSON
    case messagesMissing
}

/// The JSON object the client put in `httpBody`.
func httpBodyObject(_ request: URLRequest) throws -> [String: Any] {
    guard let data = request.httpBody else { throw RequestFixtureError.missingBody }
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw RequestFixtureError.bodyIsNotJSON
    }
    return object
}

// MARK: - Consumption

struct StreamOutcome {
    var deltas: [String] = []
    var usages: [TokenUsage] = []
    var error: LLMError?
    /// Set when the failure was not an `LLMError`, so a stub throwing
    /// `CoreError.notImplemented` is never mistaken for a mapped transport error.
    var errorDescription: String?
    var timedOut = false

    /// Nothing failed and the stream finished on its own.
    var isClean: Bool { error == nil && errorDescription == nil && !timedOut }
}

/// Drains a client stream. Bounded: a client that never finishes fails the test
/// in `timeout` instead of hanging the whole suite.
func drain(
    _ stream: AsyncThrowingStream<LLMStreamEvent, Error>,
    timeout: Duration = .seconds(2)
) async -> StreamOutcome {
    let consumed = await withTaskGroup(of: StreamOutcome?.self, returning: StreamOutcome?.self) { group in
        group.addTask { await consume(stream) }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
    if let outcome = consumed {
        return outcome
    }
    var timedOut = StreamOutcome()
    timedOut.timedOut = true
    timedOut.errorDescription = "client stream did not finish within \(timeout)"
    return timedOut
}

private func consume(_ stream: AsyncThrowingStream<LLMStreamEvent, Error>) async -> StreamOutcome {
    var outcome = StreamOutcome()
    do {
        for try await event in stream {
            switch event {
            case .delta(let text):
                outcome.deltas.append(text)
            case .usage(let usage):
                outcome.usages.append(usage)
            }
        }
    } catch {
        if let llmError = error as? LLMError {
            outcome.error = llmError
        } else {
            outcome.errorDescription = String(describing: error)
        }
    }
    return outcome
}

// MARK: - Assertions

func isNetworkError(_ error: LLMError?) -> Bool {
    if case .network = error { return true }
    return false
}

func networkDescription(_ error: LLMError?) -> String? {
    if case .network(let message) = error { return message }
    return nil
}

/// Polls `condition` without sleeping the suite. Used only for cancellation,
/// where the only available signal is "eventually true".
func waitUntil(
    timeout: Duration = .seconds(1),
    _ condition: @Sendable () async -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if await condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return await condition()
}

actor FirstDeltaSink {
    private(set) var sawDelta = false

    func noteDelta() { sawDelta = true }
}

// MARK: - Keychain environment probe

/// Whether this host can store a keychain item at all. Discovered once, by
/// trying: some sandboxes refuse `SecItemAdd` with a non-contract status
/// (this machine returns 100001), and SPEC v0.2 §4 says such a test skips
/// instead of failing. Reading a missing item still works everywhere, so
/// "not found" semantics are asserted unconditionally.
enum KeychainProbe {
    /// `errSecSuccess`, `errSecDuplicateItem`, or the platform's refusal code.
    static let addStatus: Int32 = probeAdd()

    static var usable: Bool {
        addStatus == errSecSuccess || addStatus == errSecDuplicateItem
    }

    private static func probeAdd() -> Int32 {
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.readdeep.llm.tests.probe",
            kSecAttrAccount as String: UUID().uuidString,
            kSecValueData as String: Data("probe".utf8),
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecSuccess {
            SecItemDelete(attributes as CFDictionary)
        }
        return status
    }
}
