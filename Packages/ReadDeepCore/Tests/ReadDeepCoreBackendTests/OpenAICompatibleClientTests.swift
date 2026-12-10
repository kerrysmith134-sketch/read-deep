import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/OpenAICompatibleClient")
struct OpenAICompatibleClientTests {
    private func makeClient(
        _ transport: any LLMTransport,
        base: String = "https://api.deepseek.com"
    ) throws -> OpenAICompatibleClient {
        let url = try #require(URL(string: base))
        return OpenAICompatibleClient(baseURL: url, apiKey: "sk-test", transport: transport)
    }

    private func sampleRequest(jsonMode: Bool = true) -> ChatRequest {
        ChatRequest(
            model: "deepseek-chat",
            messages: [
                ChatMessage(role: .system, content: "你是一位陪读教练。"),
                ChatMessage(role: .user, content: "我刚读完第一章。"),
            ],
            temperature: 0.3,
            maxTokens: 128,
            jsonMode: jsonMode
        )
    }

    private func bodyObject(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: data)
        return try #require(object as? [String: Any])
    }

    private func sse(_ text: String) -> FakeTransport.Script {
        FakeTransport.Script(raw: text)
    }

    // MARK: URL

    @Test(
        "base URL is normalized before appending chat/completions",
        arguments: [
            ("https://api.deepseek.com", "https://api.deepseek.com/chat/completions"),
            ("https://api.deepseek.com/", "https://api.deepseek.com/chat/completions"),
            ("https://api.deepseek.com/v1", "https://api.deepseek.com/v1/chat/completions"),
            ("https://api.deepseek.com/v1/", "https://api.deepseek.com/v1/chat/completions"),
            ("https://api.deepseek.com/v1///", "https://api.deepseek.com/v1/chat/completions"),
        ]
    )
    func endpoint(base: String, expected: String) async throws {
        let transport = FakeTransport([sse("data: [DONE]\n\n")])
        let client = try makeClient(transport, base: base)

        _ = try await StreamProbe.events(client, sampleRequest())

        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == expected)
    }

    // MARK: Request shape

    @Test("request carries method, headers and streamed JSON body")
    func requestShape() async throws {
        let transport = FakeTransport([sse("data: [DONE]\n\n")])
        let client = try makeClient(transport)

        _ = try await StreamProbe.events(client, sampleRequest())

        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test")

        let body = try bodyObject(request)
        #expect(body["model"] as? String == "deepseek-chat")
        #expect(body["stream"] as? Bool == true)
        #expect(body["temperature"] as? Double == 0.3)
        #expect(body["max_tokens"] as? Int == 128)

        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.count == 2)
        #expect(messages[0]["role"] as? String == "system")
        #expect(messages[0]["content"] as? String == "你是一位陪读教练。")
        #expect(messages[1]["role"] as? String == "user")

        let format = try #require(body["response_format"] as? [String: Any])
        #expect(format["type"] as? String == "json_object")
        #expect(format.count == 1)
    }

    @Test("json mode off omits response_format")
    func jsonModeOff() async throws {
        let transport = FakeTransport([sse("data: [DONE]\n\n")])
        let client = try makeClient(transport)

        _ = try await StreamProbe.events(client, sampleRequest(jsonMode: false))

        let body = try bodyObject(try #require(transport.requests.first))
        #expect(body["response_format"] == nil)
        #expect(body["stream"] as? Bool == true)
    }

    // MARK: SSE decoding

    @Test("deltas stream in order and DONE ends the stream")
    func deltas() async throws {
        let transport = FakeTransport([
            sse(
                """
                data: {"choices":[{"delta":{"content":"你"}}]}

                data: {"choices":[{"delta":{"content":"好"}}]}

                data: [DONE]

                """
            )
        ])
        let client = try makeClient(transport)

        let events = try await StreamProbe.events(client, sampleRequest())
        #expect(events == [.delta("你"), .delta("好")])
    }

    @Test("a line split across byte chunks is only decoded once complete")
    func partialLine() async throws {
        let text = "data: {\"choices\":[{\"delta\":{\"content\":\"跨块中文\"}}]}\n\ndata: [DONE]\n\n"
        let bytes = Array(text.utf8)
        var chunks: [Data] = []
        var index = 0
        while index < bytes.count {
            let end = min(index + 5, bytes.count)
            chunks.append(Data(bytes[index..<end]))
            index = end
        }
        let transport = FakeTransport([
            .init(events: [.response(statusCode: 200)] + chunks.map { .bytes($0) })
        ])
        let client = try makeClient(transport)

        let events = try await StreamProbe.events(client, sampleRequest())
        #expect(events == [.delta("跨块中文")])
    }

    @Test("usage chunk is reported and empty choices produce nothing")
    func usage() async throws {
        let transport = FakeTransport([
            sse(
                """
                data: {"choices":[{"delta":{"role":"assistant","content":null}}]}

                data: {"choices":[{"delta":{"content":"A"}}]}

                data: {"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":34}}

                data: [DONE]

                """
            )
        ])
        let client = try makeClient(transport)

        let events = try await StreamProbe.events(client, sampleRequest())
        #expect(events == [.delta("A"), .usage(.reported(input: 12, output: 34))])
    }

    @Test("comments, blank lines and bad payloads are skipped")
    func badLines() async throws {
        let transport = FakeTransport([
            sse(
                """
                : keep-alive
                event: message

                data: not-json

                data: {"choices":[{"delta":{"content":"ok"}}]}

                data: {"unexpected":true}

                """
            )
        ])
        let client = try makeClient(transport)

        let events = try await StreamProbe.events(client, sampleRequest())
        #expect(events == [.delta("ok")])
    }

    @Test("a stream that ends without DONE still finishes cleanly")
    func naturalEnd() async throws {
        let transport = FakeTransport([sse("data: {\"choices\":[{\"delta\":{\"content\":\"尾\"}}]}\n")])
        let client = try makeClient(transport)

        let events = try await StreamProbe.events(client, sampleRequest())
        #expect(events == [.delta("尾")])
    }

    // MARK: Status codes

    @Test(
        "non-200 responses map to LLMError",
        arguments: [
            (401, LLMError.unauthorized),
            (402, LLMError.insufficientBalance),
            (429, LLMError.rateLimited),
            (500, LLMError.server(status: 500)),
            (503, LLMError.server(status: 503)),
            (418, LLMError.server(status: 418)),
        ]
    )
    func statusMapping(status: Int, expected: LLMError) async throws {
        let transport = FakeTransport([
            .init(events: [
                .response(statusCode: status),
                .bytes(Data("data: {\"choices\":[{\"delta\":{\"content\":\"ignored\"}}]}\n\n".utf8)),
            ])
        ])
        let client = try makeClient(transport)

        let error = await StreamProbe.failure(client, sampleRequest())
        #expect(error as? LLMError == expected)
    }

    // MARK: Transport error mapping

    @Test("URLError.timedOut maps to .timeout")
    func timedOut() async throws {
        let transport = FakeTransport([.init(events: [], error: URLError(.timedOut))])
        let client = try makeClient(transport)

        let error = await StreamProbe.failure(client, sampleRequest())
        #expect(error as? LLMError == .timeout)
    }

    @Test("URLError.cancelled maps to .cancelled")
    func cancelled() async throws {
        let transport = FakeTransport([.init(events: [], error: URLError(.cancelled))])
        let client = try makeClient(transport)

        let error = await StreamProbe.failure(client, sampleRequest())
        #expect(error as? LLMError == .cancelled)
    }

    @Test("other URLError maps to .network")
    func otherURLError() async throws {
        let transport = FakeTransport([.init(events: [], error: URLError(.notConnectedToInternet))])
        let client = try makeClient(transport)

        let error = await StreamProbe.failure(client, sampleRequest())
        #expect(isNetworkFailure(error))
    }

    @Test("non-URLError maps to .network")
    func otherError() async throws {
        struct Boom: Error {}
        let transport = FakeTransport([.init(events: [], error: Boom())])
        let client = try makeClient(transport)

        let error = await StreamProbe.failure(client, sampleRequest())
        #expect(isNetworkFailure(error))
    }

    // MARK: Cancellation

    @Test("breaking out of the consumer stream cancels the transport")
    func consumerCancellation() async throws {
        let transport = HangingTransport()
        let client = try makeClient(transport)

        var received: [LLMStreamEvent] = []
        for try await event in client.stream(sampleRequest()) {
            received.append(event)
            break
        }
        #expect(received == [.delta("A")])

        let stopped = await waitUntil { transport.terminated }
        #expect(stopped)
    }
}
