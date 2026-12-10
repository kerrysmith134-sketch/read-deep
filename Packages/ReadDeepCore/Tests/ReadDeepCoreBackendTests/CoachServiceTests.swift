import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/CoachService")
struct CoachServiceTests {
    let candidates = [
        Fixtures.move("uni_example"),
        Fixtures.move("lit_fict_detail"),
        Fixtures.move("uni_unknown"),
        Fixtures.move("uni_short"),
        Fixtures.move("uni_stuck"),
        Fixtures.move("uni_recap"),
    ]

    private var context: CoachContext {
        Fixtures.context(stage: .retell)
    }

    private func service(_ llm: MockLLM) -> CoachService {
        CoachService(llm: llm)
    }

    @Test("empty candidates throw invalidContext before calling the model")
    func emptyCandidates() async {
        let llm = MockLLM(scripts: [])
        let coach = service(llm)
        do {
            _ = try await coach.respond(context: context, candidates: [])
            Issue.record("expected invalidContext")
        } catch let error as CoreError {
            #expect(error == .invalidContext("no candidates"))
        } catch {
            Issue.record("unexpected error: \(error)")
        }
        #expect(llm.callCount == 0)
    }

    @Test("streamed deltas are concatenated and parsed")
    func happyPath() async throws {
        let json = CoachJSON.valid()
        let llm = MockLLM(scripts: [CoachJSON.chunks(of: json)])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.output == CoachOutput(
            profile: .literature,
            stage: .clarify,
            moveID: "uni_example",
            acknowledgment: "我听到你说的了。",
            question: "你能举一个具体的例子吗？",
            stop: false
        ))
        #expect(!result.regenerated)
        #expect(!result.usedSafeFallback)
        #expect(result.promptVersion == "coach-v1")
        #expect(result.candidateMoveIDs == candidates.prefix(5).map(\.id))
        #expect(llm.callCount == 1)
    }

    @Test("request shape matches the contract")
    func requestShape() async throws {
        let llm = MockLLM(json: CoachJSON.valid())
        _ = try await service(llm).respond(context: context, candidates: candidates)
        let request = try #require(llm.requests.first)
        #expect(request.model == "agnes-3.0-flash")
        #expect(request.temperature == 0.6)
        #expect(request.maxTokens == 300)
        #expect(request.jsonMode)
        #expect(request.messages.count == 1)
        #expect(request.messages.first?.role == .system)
        #expect(request.messages.first?.content.contains("[Task]") == true)
    }

    @Test("markdown fences and surrounding prose are stripped")
    func fencedJSON() async throws {
        let json = CoachJSON.valid()
        let streamed = "好的，这是结果：\n```json\n\(json)\n```\n希望有帮助。"
        let llm = MockLLM(scripts: [CoachJSON.chunks(of: streamed)])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.output.moveID == "uni_example")
        #expect(!result.regenerated)
    }

    @Test("usage events are ignored and do not corrupt the payload")
    func usageIgnored() async throws {
        let script = MockLLM.Script(
            chunks: [CoachJSON.valid()],
            usage: .reported(input: 100, output: 50)
        )
        let llm = MockLLM(scripts: [script])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.output.stage == .clarify)
    }

    @Test("a guardrail violation triggers exactly one regeneration")
    func regenerationOnViolation() async throws {
        let bad = CoachJSON.valid(question: "他想要什么？他为什么这样？")
        let good = CoachJSON.valid(question: "他真正想要的是什么？")
        let llm = MockLLM(scripts: [MockLLM.Script(json: bad), MockLLM.Script(json: good)])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.output.question == "他真正想要的是什么？")
        #expect(result.regenerated)
        #expect(!result.usedSafeFallback)
        #expect(llm.callCount == 2)
        #expect(llm.requests[1].messages.first?.content.contains("[Correction]") == true)
        #expect(llm.requests[1].messages.first?.content.contains("上一次输出不对") == true)
    }

    @Test("invalid JSON triggers a regeneration")
    func regenerationOnInvalidJSON() async throws {
        let llm = MockLLM(scripts: [
            MockLLM.Script(chunks: ["这不是 JSON"]),
            MockLLM.Script(json: CoachJSON.valid()),
        ])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.regenerated)
        #expect(!result.usedSafeFallback)
        #expect(llm.callCount == 2)
    }

    @Test("two failures fall back to the exact safe move")
    func safeFallback() async throws {
        let llm = MockLLM(scripts: [
            MockLLM.Script(chunks: ["nope"]),
            MockLLM.Script(chunks: ["still nope"]),
        ])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.usedSafeFallback)
        #expect(result.regenerated)
        #expect(result.output == CoachOutput(
            profile: .literature,
            stage: .retell,
            moveID: "uni_example",
            acknowledgment: "我听到你说的了。",
            question: "你能举一个具体的例子吗？",
            stop: false
        ))
        #expect(result.promptVersion == "coach-v1")
        #expect(llm.callCount == 2)
    }

    @Test("a violation on the second attempt also falls back")
    func secondViolationFallback() async throws {
        let bad = CoachJSON.valid(question: "他想要什么？他为什么这样？")
        let llm = MockLLM(scripts: [MockLLM.Script(json: bad), MockLLM.Script(json: bad)])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.usedSafeFallback)
        #expect(result.output.moveID == "uni_example")
    }

    @Test("stop=true output is accepted on the first attempt")
    func stopPath() async throws {
        let stopCandidates = [Fixtures.move("uni_stop")]
        let stopJSON = CoachJSON.valid(
            stage: "retell",
            moveID: "uni_stop",
            acknowledgment: "好，到这里。",
            question: "",
            stop: true
        )
        let llm = MockLLM(scripts: [MockLLM.Script(json: stopJSON)])
        let result = try await service(llm).respond(context: context, candidates: stopCandidates)
        #expect(result.output.stop)
        #expect(!result.regenerated)
        #expect(llm.callCount == 1)
        #expect(result.candidateMoveIDs == ["uni_stop"])
    }

    @Test("stream errors propagate unchanged and do not fall back")
    func streamError() async {
        let llm = MockLLM(scripts: [MockLLM.Script(chunks: [], error: .network("boom"))])
        let coach = service(llm)
        do {
            _ = try await coach.respond(context: context, candidates: candidates)
            Issue.record("expected the stream error to propagate")
        } catch let error as LLMError {
            #expect(error == .network("boom"))
        } catch {
            Issue.record("unexpected error: \(error)")
        }
        #expect(llm.callCount == 1)
    }

    @Test("response profile and stage are those of the model, validated against context")
    func profileStageFromModel() async throws {
        let llm = MockLLM(json: CoachJSON.valid(profile: "science"))
        let coach = service(llm)
        let result = try await coach.respond(context: context, candidates: candidates)
        // profile mismatch: first output violates, second is the mock's empty
        // script (invalid JSON) so the service falls back.
        #expect(result.usedSafeFallback)
        #expect(result.output.profile == .literature)
        #expect(result.output.stage == .retell)
    }

    @Test("braces inside string values do not break extraction")
    func braceExtraction() async throws {
        let json = CoachJSON.valid(acknowledgment: "你说 A{B} 不重要，我记下了。")
        let streamed = "结果如下：\(json)"
        let llm = MockLLM(scripts: [CoachJSON.chunks(of: streamed)])
        let result = try await service(llm).respond(context: context, candidates: candidates)
        #expect(result.output.acknowledgment == "你说 A{B} 不重要，我记下了。")
        #expect(!result.regenerated)
    }
}
