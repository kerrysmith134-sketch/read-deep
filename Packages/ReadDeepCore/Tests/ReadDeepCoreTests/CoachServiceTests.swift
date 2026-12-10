import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.5 — CoachService.respond
//
// 1. empty candidates -> CoreError.invalidContext("no candidates")
// 2. render -> ChatRequest(model:, messages: [.system(bundle.text)], jsonMode: true,
//    maxTokens: 300)
// 3. consume the stream; only .delta is appended; .usage ignored; stream errors
//    propagate unchanged
// 4. parse JSON: strip code fences, slice first "{ " to last "}", decode CoachOutput;
//    a decode failure counts as one violation (invalidJSON) and triggers exactly one
//    regeneration
// 6. regenerated prompt appends "\n[Correction]\n..." and asks for legal JSON only
// 7. second failure -> safe fallback with the literal strings below
// 8. promptVersion = bundle.version, candidateMoveIDs = first <=5 candidate ids
// 9. stop=true is returned after the first clean check, with no extra request
// =============================================================================

// MARK: - Mock LLM

/// Scripted LLM client: one `Step` per `stream(_:)` call, recording every request.
actor MockLLMClient: LLMClient {
    enum Step: Sendable {
        case events([LLMStreamEvent])
        case failure(LLMError)
    }

    private var steps: [Step]
    private var recorded: [ChatRequest] = []

    init(steps: [Step]) {
        self.steps = steps
    }

    nonisolated func stream(_ request: ChatRequest) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { await self.serve(request, continuation) }
        }
    }

    private func serve(
        _ request: ChatRequest,
        _ continuation: AsyncThrowingStream<LLMStreamEvent, Error>.Continuation
    ) {
        recorded.append(request)
        guard !steps.isEmpty else {
            continuation.finish()
            return
        }
        switch steps.removeFirst() {
        case let .events(events):
            for event in events { continuation.yield(event) }
            continuation.finish()
        case let .failure(error):
            continuation.finish(throwing: error)
        }
    }

    func requests() -> [ChatRequest] { recorded }
}

// MARK: - Tests

@Suite("CoachService")
struct CoachServiceTests {
    private let profile = ProfileContext(genre: .literature, subgenre: "fiction", mode: .character)
    private let candidates: [CoachMove] = [
        makeMove(id: "m1", genre: "literature", subgenre: "fiction", mode: "character", stage: "clarify", move: "问视角"),
        makeMove(id: "m2", genre: "literature", subgenre: "fiction", mode: "character", stage: "clarify", move: "问人物欲望"),
        makeMove(id: "m3", genre: "any", stage: "clarify", move: "给例子"),
    ]

    private func context() -> CoachContext {
        makeContext(
            goal: "读懂人物动机",
            profile: profile,
            stage: .clarify,
            recentTurns: [makeTurn(role: .user, content: "主角很矛盾")]
        )
    }

    private func service(_ steps: [MockLLMClient.Step]) -> (CoachService, MockLLMClient) {
        let mock = MockLLMClient(steps: steps)
        let service = CoachService(llm: mock, model: "test-model")
        return (service, mock)
    }

    private func delta(_ text: String) -> MockLLMClient.Step {
        .events([.delta(text)])
    }

    // MARK: Normal path

    @Test("a clean first response is returned without regeneration")
    func cleanResponse() async throws {
        let (service, mock) = service([delta(coachJSON())])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.output == makeOutput())
        #expect(result.regenerated == false)
        #expect(result.usedSafeFallback == false)
        #expect(result.promptVersion == "coach-v1")
        let requestCount = await mock.requests().count
        #expect(requestCount == 1)
    }

    @Test("the request carries the documented model, system message, JSON mode and token cap")
    func requestShape() async throws {
        let (service, mock) = service([delta(coachJSON())])
        _ = try await service.respond(context: context(), candidates: candidates)
        let requests = await mock.requests()
        let request = try #require(requests.first)
        #expect(request.model == "test-model")
        #expect(request.maxTokens == 300)
        #expect(request.jsonMode == true)
        #expect(request.messages.count == 1)
        #expect(request.messages.first?.role == .system)
        #expect(request.messages.first?.content.isEmpty == false)
    }

    @Test("candidateMoveIDs reports the first five candidate ids")
    func candidateMoveIDs() async throws {
        let seven = (1...7).map { makeMove(id: "m\($0)", stage: "clarify", move: "招式\($0)") }
        let (service, _) = service([delta(coachJSON())])
        let result = try await service.respond(context: context(), candidates: seven)
        #expect(result.candidateMoveIDs == ["m1", "m2", "m3", "m4", "m5"])
    }

    @Test("the prompt on the first request is the assembler's deterministic bundle")
    func promptIsAssembled() async throws {
        let ctx = context()
        let (service, mock) = service([delta(coachJSON())])
        _ = try await service.respond(context: ctx, candidates: candidates)
        let requests = await mock.requests()
        let request = try #require(requests.first)
        let expected = PromptAssembler().render(context: ctx, candidates: candidates)
        #expect(request.messages.first?.content == expected.text)
    }

    @Test("a JSON response wrapped in a markdown code fence still parses")
    func fencedJSON() async throws {
        let fenced = "好的，这是结果：\n```json\n\(coachJSON())\n```\n希望有帮助。"
        let (service, mock) = service([.events([.delta(fenced)])])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.output.question == "这段是谁在讲？")
        let requestCount = await mock.requests().count
        #expect(requestCount == 1)
    }

    @Test("usage events are ignored and deltas are concatenated")
    func usageIgnored() async throws {
        let split = Array(coachJSON()).map(String.init)
        var events: [LLMStreamEvent] = [.usage(.reported(input: 10, output: 20))]
        events.append(contentsOf: split.map { .delta($0) })
        let (service, _) = service([.events(events)])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.output == makeOutput())
    }

    @Test("prose around the JSON object is tolerated")
    func surroundingProse() async throws {
        let prose = "先复述一句。\n\(coachJSON())\n就这些。"
        let (service, _) = service([.events([.delta(prose)])])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.output.moveID == "m1")
    }

    // MARK: Guardrail regeneration

    @Test("two question marks trigger one regeneration that then succeeds")
    func multipleQuestionsThenSuccess() async throws {
        let bad = coachJSON(question: "这段是谁在讲？为什么这样安排？")
        let good = coachJSON(question: "这段是谁在讲？")
        let (service, mock) = service([delta(bad), delta(good)])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.regenerated == true)
        #expect(result.usedSafeFallback == false)
        #expect(result.output.question == "这段是谁在讲？")
        let requests = await mock.requests()
        #expect(requests.count == 2)
        let correction = try #require(requests.last?.messages.first?.content)
        #expect(correction.contains("[Correction]"))
        #expect(correction.contains("只输出合法 JSON"))
    }

    @Test("an invalid JSON first response triggers one regeneration that then succeeds")
    func invalidJSONThenSuccess() async throws {
        let (service, mock) = service([delta("抱歉，我无法回答。"), delta(coachJSON())])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.regenerated == true)
        #expect(result.usedSafeFallback == false)
        #expect(result.output == makeOutput())
        let requestCount = await mock.requests().count
        #expect(requestCount == 2)
    }

    @Test("a first response with a banned phrase is regenerated")
    func bannedPhraseThenSuccess() async throws {
        let bad = coachJSON(question: "这一章讲了什么？")
        let (service, mock) = service([delta(bad), delta(coachJSON())])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.regenerated == true)
        #expect(result.usedSafeFallback == false)
        let requestCount = await mock.requests().count
        #expect(requestCount == 2)
    }

    @Test("a first response with an illegal stage is regenerated")
    func illegalStageThenSuccess() async throws {
        let bad = coachJSON(stage: "transfer")
        let (service, mock) = service([delta(bad), delta(coachJSON())])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.regenerated == true)
        #expect(result.usedSafeFallback == false)
        let requestCount = await mock.requests().count
        #expect(requestCount == 2)
    }

    // MARK: Safe fallback

    @Test("two violating responses fall back to the documented safe move")
    func safeFallbackAfterTwoViolations() async throws {
        let bad = coachJSON(question: "第一问？第二问？")
        let (service, mock) = service([delta(bad), delta(bad)])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.regenerated == true)
        #expect(result.usedSafeFallback == true)
        #expect(result.output.profile == context().profile.genre)
        #expect(result.output.stage == context().stage)
        #expect(result.output.moveID == "uni_example")
        #expect(result.output.acknowledgment == "我听到你说的了。")
        #expect(result.output.question == "你能举一个具体的例子吗？")
        #expect(result.output.stop == false)
        let requestCount = await mock.requests().count
        #expect(requestCount == 2)
    }

    @Test("two invalid JSON responses also fall back")
    func safeFallbackAfterInvalidJSON() async throws {
        let (service, _) = service([delta("not json"), delta("still not json")])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.usedSafeFallback == true)
        #expect(result.output.moveID == "uni_example")
    }

    @Test("the fallback keeps the caller's profile and stage")
    func fallbackKeepsStage() async throws {
        let ctx = makeContext(
            profile: ProfileContext(genre: .science, mode: .method),
            stage: .challenge
        )
        let (service, _) = service([delta("nope"), delta("nope")])
        let result = try await service.respond(context: ctx, candidates: candidates)
        #expect(result.output.profile == .science)
        #expect(result.output.stage == .challenge)
    }

    // MARK: stop = true

    @Test("a clean stop response is returned after a single request")
    func stopReturnsImmediately() async throws {
        let stopJSON = coachJSON(
            acknowledgment: "",
            question: "",
            stop: true
        )
        let (service, mock) = service([delta(stopJSON)])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.output.stop == true)
        #expect(result.regenerated == false)
        #expect(result.usedSafeFallback == false)
        let requestCount = await mock.requests().count
        #expect(requestCount == 1)
    }

    // MARK: Errors

    @Test("empty candidates throw invalidContext before any request")
    func emptyCandidates() async throws {
        let (service, mock) = service([delta(coachJSON())])
        await #expect(throws: CoreError.invalidContext("no candidates")) {
            _ = try await service.respond(context: context(), candidates: [])
        }
        let requests = await mock.requests()
        #expect(requests.isEmpty)
    }

    @Test("stream errors are propagated unchanged")
    func streamErrorPropagates() async throws {
        let (service, mock) = service([.failure(.network("boom"))])
        await #expect(throws: LLMError.network("boom")) {
            _ = try await service.respond(context: context(), candidates: candidates)
        }
        let requestCount = await mock.requests().count
        #expect(requestCount == 1)
    }

    @Test("a timeout error is not converted into a coach output")
    func timeoutPropagates() async throws {
        let (service, _) = service([.failure(.timeout)])
        await #expect(throws: LLMError.timeout) {
            _ = try await service.respond(context: context(), candidates: candidates)
        }
    }

    @Test("an empty stream is treated as invalid JSON and regenerated once")
    func emptyStream() async throws {
        let (service, mock) = service([.events([]), delta(coachJSON())])
        let result = try await service.respond(context: context(), candidates: candidates)
        #expect(result.regenerated == true)
        #expect(result.usedSafeFallback == false)
        let requestCount = await mock.requests().count
        #expect(requestCount == 2)
    }
}

// MARK: - Test double self-check

/// Guards the mock itself: the CoachService tests depend on this double emitting
/// scripted events and recording requests. These two tests run against the stub
/// today, so a broken double cannot masquerade as a backend failure later.
@Suite("MockLLMClient")
struct MockLLMClientTests {
    private func request() -> ChatRequest {
        ChatRequest(model: "test-model", messages: [ChatMessage(role: .system, content: "prompt")])
    }

    @Test("the mock emits its scripted deltas and records the request")
    func emitsScriptedEvents() async throws {
        let mock = MockLLMClient(steps: [.events([.delta("a"), .delta("b")])])
        var received: [LLMStreamEvent] = []
        for try await event in mock.stream(request()) {
            received.append(event)
        }
        #expect(received == [.delta("a"), .delta("b")])
        let requests = await mock.requests()
        #expect(requests.count == 1)
        #expect(requests.first?.model == "test-model")
    }

    @Test("the mock rethrows its scripted failure")
    func emitsScriptedFailure() async throws {
        let mock = MockLLMClient(steps: [.failure(.timeout)])
        await #expect(throws: LLMError.timeout) {
            for try await _ in mock.stream(request()) {}
        }
        let requests = await mock.requests()
        #expect(requests.count == 1)
    }
}
