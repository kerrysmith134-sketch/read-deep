import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// End-to-end BYOK check against scripts/sse_stub_server.py.
//
// Skipped unless the harness sets READDEEP_SSE_URL; run it with
// `scripts/verify_byok.sh` so no real key or internet is involved.
// =============================================================================

@Suite("Live BYOK integration")
struct LiveBYOKIntegrationTests {
    @Test("the coach pipeline streams a real HTTP SSE reply")
    func coachOverLocalHTTP() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard
            let base = environment["READDEEP_SSE_URL"].flatMap(URL.init(string:)),
            let logPath = environment["READDEEP_SSE_LOG"]
        else {
            // No local stub running: this suite is opt-in.
            return
        }

        let profile = ProfileContext(genre: .practical, subgenre: "any", mode: .framework)
        let library = CoachMoveLibrary.builtIn()
        let candidates = library.candidates(for: profile, stage: .retell)
        #expect(!candidates.isEmpty)

        let context = CoachContext(
            goal: "弄清差序格局在今天的边界",
            profile: profile,
            stage: .retell,
            recentTurns: [
                TurnSnapshot(role: .user, content: "他把关系讲成水波纹，越推越薄。"),
                TurnSnapshot(role: .assistant, content: "「差序格局」这三个字，如果用你家里的一件事来说，会是哪件？"),
            ]
        )
        let coach = CoachService(
            llm: OpenAICompatibleClient(baseURL: base, apiKey: "test-key", transport: URLSessionTransport()),
            model: "stub-model"
        )

        let result = try await coach.respond(context: context, candidates: candidates)

        #expect(result.usedSafeFallback == false)
        #expect(result.regenerated == false)
        #expect(result.promptVersion == "coach-v1")
        #expect(result.output.profile == .practical)
        #expect(result.output.stage == .retell)
        #expect(candidates.map(\.id).contains(result.output.moveID))
        #expect(result.output.question == "如果那次他没借，你觉得关系会变成什么样？")

        let log = try String(contentsOfFile: logPath, encoding: .utf8)
        let entry = try #require(log.split(separator: "\n").first)
        let request = try #require(
            try JSONSerialization.jsonObject(with: Data(entry.utf8)) as? [String: Any]
        )
        #expect(request["path"] as? String == "/chat/completions")
        #expect(request["authorization"] as? String == "Bearer test-key")
        #expect((request["accept"] as? String)?.contains("text/event-stream") == true)

        let body = try #require(request["body"] as? String)
        #expect(body.contains("\"model\":\"stub-model\""))
        #expect(body.contains("\"stream\":true"))
        #expect(body.contains("\"response_format\""))
        // The prompt may contain what the reader typed, but never book metadata.
        #expect(!body.contains("乡土中国"))
    }
}
