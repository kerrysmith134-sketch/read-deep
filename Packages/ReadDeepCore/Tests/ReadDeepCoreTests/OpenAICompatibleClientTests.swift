import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC-v0.2 §2.1 — OpenAICompatibleClient
//
// Every test drives the client against `FakeTransport`, so nothing here opens a
// socket. Chunk boundaries are chosen by the test to exercise the SSE buffer.
// =============================================================================

private enum SampleTransportError: Error, Sendable {
    case boom
}

@Suite("OpenAICompatibleClient")
struct OpenAICompatibleClientTests {
    // MARK: - Harness

    private func makeClient(
        _ transport: FakeTransport,
        baseURL: String = "https://api.deepseek.com",
        apiKey: String = "sk-test-key"
    ) -> OpenAICompatibleClient {
        // The literals below are always well formed; the fallback only keeps a
        // typo from crashing the whole test process.
        let url = URL(string: baseURL) ?? URL(fileURLWithPath: "/")
        return OpenAICompatibleClient(baseURL: url, apiKey: apiKey, transport: transport)
    }

    private func run(
        events: [TransportEvent] = [],
        error: (any Error & Sendable)? = nil,
        hangs: Bool = false,
        baseURL: String = "https://api.deepseek.com",
        apiKey: String = "sk-test-key",
        request: ChatRequest = chatRequest()
    ) async -> (outcome: StreamOutcome, recorder: FakeTransportRecorder) {
        let recorder = FakeTransportRecorder()
        let transport = FakeTransport(
            events: events,
            error: error,
            hangsAfterEvents: hangs,
            recorder: recorder
        )
        let client = makeClient(transport, baseURL: baseURL, apiKey: apiKey)
        let outcome = await drain(client.stream(request))
        return (outcome, recorder)
    }

    // MARK: - URL joining (§2.1.1)

    @Test("a bare base URL gets /chat/completions appended")
    func urlBare() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            baseURL: "https://api.deepseek.com"
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.url?.absoluteString == "https://api.deepseek.com/chat/completions")
    }

    @Test("a single trailing slash does not double the separator")
    func urlTrailingSlash() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            baseURL: "https://api.deepseek.com/"
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.url?.absoluteString == "https://api.deepseek.com/chat/completions")
    }

    @Test("a /v1 base URL keeps the version segment")
    func urlVersionPath() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            baseURL: "https://api.deepseek.com/v1/"
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.url?.absoluteString == "https://api.deepseek.com/v1/chat/completions")
    }

    @Test("a /v1 base URL without a slash keeps the version segment")
    func urlVersionPathNoSlash() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            baseURL: "https://api.deepseek.com/v1"
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.url?.absoluteString == "https://api.deepseek.com/v1/chat/completions")
    }

    @Test("repeated trailing slashes are normalized away")
    func urlRepeatedTrailingSlashes() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            baseURL: "https://api.example.com/base//"
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.url?.absoluteString == "https://api.example.com/base/chat/completions")
    }

    @Test("an explicit port survives the join")
    func urlPort() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            baseURL: "http://127.0.0.1:8080/v1"
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.url?.absoluteString == "http://127.0.0.1:8080/v1/chat/completions")
    }

    // MARK: - Request shape (§2.1.2)

    @Test("the request is a POST")
    func methodIsPost() async throws {
        let (_, recorder) = await run(events: [.response(statusCode: 200)])
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.httpMethod == "POST")
    }

    @Test("the key is sent as a bearer token")
    func authorizationHeader() async throws {
        let (_, recorder) = await run(events: [.response(statusCode: 200)], apiKey: "sk-abc-123")
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-abc-123")
    }

    @Test("the request asks for JSON in and SSE out")
    func contentAndAcceptHeaders() async throws {
        let (_, recorder) = await run(events: [.response(statusCode: 200)])
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        let contentType = request.value(forHTTPHeaderField: "Content-Type") ?? ""
        #expect(contentType.hasPrefix("application/json"))
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
    }

    @Test("exactly one Authorization header is present")
    func singleAuthorizationHeader() async throws {
        let (_, recorder) = await run(events: [.response(statusCode: 200)])
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        let headers = request.allHTTPHeaderFields ?? [:]
        let authorizationCount = headers.keys.filter {
            $0.lowercased() == "authorization"
        }.count
        #expect(authorizationCount == 1)
    }

    @Test("the body carries model, stream flag, temperature and max_tokens")
    func bodyCoreKeys() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            request: chatRequest(model: "deepseek-chat", temperature: 0.7, maxTokens: 128)
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        let body = try httpBodyObject(request)
        #expect(body["model"] as? String == "deepseek-chat")
        #expect(body["stream"] as? Bool == true)
        let temperature = try #require(body["temperature"] as? Double)
        #expect(abs(temperature - 0.7) < 1e-9)
        #expect(body["max_tokens"] as? Int == 128)
    }

    @Test("messages preserve order, role and text")
    func bodyMessages() async throws {
        let (_, recorder) = await run(events: [.response(statusCode: 200)])
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        let body = try httpBodyObject(request)
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.count == 2)
        #expect(messages.first?["role"] as? String == "system")
        #expect(messages.first?["content"] as? String == "你是陪读，只问一个问题。")
        #expect(messages.last?["role"] as? String == "user")
        #expect(messages.last?["content"] as? String == "我读到主角离开家那一段。")
    }

    @Test("jsonMode adds a json_object response_format")
    func bodyJSONModeOn() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            request: chatRequest(jsonMode: true)
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        let body = try httpBodyObject(request)
        let format = try #require(body["response_format"] as? [String: Any])
        #expect(format["type"] as? String == "json_object")
    }

    @Test("jsonMode false omits response_format entirely")
    func bodyJSONModeOff() async throws {
        let (_, recorder) = await run(
            events: [.response(statusCode: 200)],
            request: chatRequest(jsonMode: false)
        )
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        let body = try httpBodyObject(request)
        #expect(body.keys.contains("response_format") == false)
    }

    @Test("the API key never appears in the body")
    func bodyNeverCarriesTheKey() async throws {
        let (_, recorder) = await run(events: [.response(statusCode: 200)], apiKey: "sk-body-leak-canary")
        let request = try #require(await recorder.lastRequest, "the client never called the transport")
        let bodyData = try #require(request.httpBody)
        let raw = String(decoding: bodyData, as: UTF8.self)
        #expect(raw.contains("sk-body-leak-canary") == false)
    }

    @Test("each stream call hits the transport exactly once")
    func oneRequestPerCall() async {
        let recorder = FakeTransportRecorder()
        let transport = FakeTransport(
            events: [.response(statusCode: 200), .bytes(sseBlock([deltaChunk("A")]))],
            recorder: recorder
        )
        let client = makeClient(transport)
        _ = await drain(client.stream(chatRequest()))
        _ = await drain(client.stream(chatRequest()))
        let count = await recorder.requests.count
        #expect(count == 2)
    }

    // MARK: - SSE §2.1.4

    @Test("a single event in a single chunk yields one delta")
    func sseSingleChunk() async {
        let (outcome, _) = await run(
            events: [.response(statusCode: 200), .bytes(sseBlock([deltaChunk("你好")]))]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["你好"])
    }

    @Test("the data prefix works without a space")
    func sseNoSpaceAfterData() async {
        let raw = Data("data:\(deltaChunk("A"))\n".utf8)
        let (outcome, _) = await run(events: [.response(statusCode: 200), .bytes(raw)])
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["A"])
    }

    @Test("a line split across three chunks yields one delta")
    func sseLineSplitInThree() async {
        let line = sseData([deltaChunk("跨块")])
        let bytes = [UInt8](line)
        let first = Data(bytes[0..<7])
        let second = Data(bytes[7..<20])
        let third = Data(bytes[20...])
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 200),
                .bytes(first),
                .bytes(second),
                .bytes(third),
            ]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["跨块"])
    }

    @Test("a chunk may end in the middle of a multi-byte character")
    func sseSplitInsideUTF8() async {
        let line = sseData([deltaChunk("跨块")])
        let bytes = [UInt8](line)
        // 0xE8 starts the 3-byte encoding of 跨; splitting after it leaves an
        // incomplete scalar, exactly what a real socket boundary can produce.
        let splitIndex = bytes.firstIndex(of: 0xE8).map { $0 + 1 } ?? (bytes.count / 2)
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 200),
                .bytes(Data(bytes[0..<splitIndex])),
                .bytes(Data(bytes[splitIndex...])),
            ]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["跨块"])
    }

    @Test("several events in one chunk arrive in order")
    func sseMultipleEvents() async {
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 200),
                .bytes(sseBlock([deltaChunk("一"), deltaChunk("二"), deltaChunk("三")])),
            ]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["一", "二", "三"])
    }

    @Test("DONE ends the stream and drops later data")
    func sseDoneStopsParsing() async {
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 200),
                .bytes(sseBlock([deltaChunk("A"), "[DONE]", deltaChunk("B")])),
            ]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["A"])
    }

    @Test("a usage event yields reported token usage")
    func sseUsageEvent() async {
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 200),
                .bytes(sseBlock([usageChunk(prompt: 11, completion: 7)])),
            ]
        )
        #expect(outcome.isClean)
        #expect(outcome.usages == [.reported(input: 11, output: 7)])
        #expect(outcome.deltas.isEmpty)
    }

    @Test("usage and delta can share one event")
    func sseUsageWithDelta() async {
        let payload = #"{"choices":[{"delta":{"content":"收尾"}}],"usage":{"prompt_tokens":3,"completion_tokens":4}}"#
        let (outcome, _) = await run(
            events: [.response(statusCode: 200), .bytes(sseBlock([payload]))]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["收尾"])
        #expect(outcome.usages == [.reported(input: 3, output: 4)])
    }

    @Test("a malformed JSON line is skipped without failing the stream")
    func sseBadJSONSkipped() async {
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 200),
                .bytes(sseBlock(["{not json", deltaChunk("仍然到达")])),
            ]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["仍然到达"])
    }

    @Test("a stream that ends without DONE still finishes cleanly")
    func sseEndsWithoutDone() async {
        let (outcome, _) = await run(
            events: [.response(statusCode: 200), .bytes(sseBlock([deltaChunk("A"), deltaChunk("B")]))]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["A", "B"])
    }

    @Test("an empty response body finishes cleanly")
    func sseEmptyBody() async {
        let (outcome, recorder) = await run(events: [.response(statusCode: 200)])
        #expect(outcome.isClean)
        #expect(outcome.deltas.isEmpty)
        let requestCount = await recorder.requests.count
        #expect(requestCount == 1)
    }

    @Test("metadata, comment and blank lines are ignored")
    func sseIgnoresMetadataLines() async {
        let raw = Data(": keep-alive\nevent: message\nid: 42\n\n".utf8) + Data("data: \(deltaChunk("A"))\n".utf8)
        let (outcome, _) = await run(events: [.response(statusCode: 200), .bytes(raw)])
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["A"])
    }

    @Test("a delta whose content is not a string is skipped")
    func sseNonStringContentSkipped() async {
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 200),
                .bytes(sseBlock([roleOnlyChunk, nullContentChunk, numberContentChunk, deltaChunk("OK")])),
            ]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == ["OK"])
    }

    @Test("escaped characters in content are decoded verbatim")
    func sseEscapedContent() async {
        let content = "第一行\n第二行 \"引号\""
        let (outcome, _) = await run(
            events: [.response(statusCode: 200), .bytes(sseBlock([deltaChunk(content)]))]
        )
        #expect(outcome.isClean)
        #expect(outcome.deltas == [content])
    }

    // MARK: - Status codes §2.1.3

    @Test(
        "non-200 statuses map to LLMError",
        arguments: [
            (401, LLMError.unauthorized),
            (402, .insufficientBalance),
            (429, .rateLimited),
            (500, .server(status: 500)),
            (418, .server(status: 418)),
        ]
    )
    func statusMapping(status: Int, expected: LLMError) async {
        let (outcome, _) = await run(events: [.response(statusCode: status)])
        #expect(outcome.error == expected)
        #expect(outcome.deltas.isEmpty)
    }

    @Test("a rejected status stops the stream before any delta reaches the app")
    func statusRejectsBeforeBytes() async {
        let (outcome, _) = await run(
            events: [
                .response(statusCode: 401),
                .bytes(sseBlock([deltaChunk("不该出现")])),
            ]
        )
        #expect(outcome.error == .unauthorized)
        #expect(outcome.deltas.isEmpty)
    }

    // MARK: - Transport errors §2.1.6

    @Test("a timed-out transport maps to timeout")
    func errorTimedOut() async {
        let (outcome, _) = await run(error: URLError(.timedOut))
        #expect(outcome.error == .timeout)
        #expect(outcome.deltas.isEmpty)
    }

    @Test("a cancelled transport maps to cancelled")
    func errorCancelled() async {
        let (outcome, _) = await run(error: URLError(.cancelled))
        #expect(outcome.error == .cancelled)
    }

    @Test("an offline transport maps to network with a description")
    func errorOffline() async {
        let (outcome, _) = await run(error: URLError(.notConnectedToInternet))
        #expect(isNetworkError(outcome.error))
        let message = networkDescription(outcome.error) ?? ""
        #expect(message.isEmpty == false)
    }

    @Test("a non-URLError transport failure maps to network")
    func errorCustom() async {
        let (outcome, _) = await run(error: SampleTransportError.boom)
        #expect(isNetworkError(outcome.error))
        #expect((networkDescription(outcome.error) ?? "").isEmpty == false)
    }

    @Test("a failure after a delta keeps the delta and maps the error")
    func errorAfterDelta() async {
        let (outcome, _) = await run(
            events: [.response(statusCode: 200), .bytes(sseBlock([deltaChunk("半程")]))],
            error: URLError(.notConnectedToInternet)
        )
        #expect(outcome.deltas == ["半程"])
        #expect(isNetworkError(outcome.error))
    }

    // MARK: - Cancellation §2.1.7

    @Test("breaking out of the stream cancels the transport's task")
    func cancelOnBreak() async {
        let recorder = FakeTransportRecorder()
        let transport = FakeTransport(
            events: [.response(statusCode: 200), .bytes(sseBlock([deltaChunk("A")]))],
            hangsAfterEvents: true,
            recorder: recorder
        )
        let client = makeClient(transport)
        let sink = FirstDeltaSink()
        let consumer = Task {
            do {
                for try await event in client.stream(chatRequest()) {
                    if case .delta = event {
                        await sink.noteDelta()
                        break
                    }
                }
            } catch {}
        }
        let sawDelta = await waitUntil(timeout: .seconds(2)) { await sink.sawDelta }
        if sawDelta == false { consumer.cancel() }
        let cancelled = await waitUntil(timeout: .seconds(1)) { await recorder.producerCancelled }
        consumer.cancel()
        #expect(sawDelta, "the client never delivered the first delta")
        #expect(cancelled, "breaking did not cancel the transport's producing task")
    }

    @Test("cancelling the consuming task cancels the transport's task")
    func cancelOnTaskCancellation() async {
        let recorder = FakeTransportRecorder()
        let transport = FakeTransport(
            events: [.response(statusCode: 200), .bytes(sseBlock([deltaChunk("A")]))],
            hangsAfterEvents: true,
            recorder: recorder
        )
        let client = makeClient(transport)
        let consumer = Task {
            do {
                for try await _ in client.stream(chatRequest()) {}
            } catch {}
        }
        _ = await waitUntil(timeout: .seconds(2)) {
            let yielded = await recorder.bytesYielded
            return yielded > 0
        }
        consumer.cancel()
        let cancelled = await waitUntil(timeout: .seconds(1)) { await recorder.producerCancelled }
        #expect(cancelled, "cancelling the consumer did not cancel the transport's producing task")
    }
}
