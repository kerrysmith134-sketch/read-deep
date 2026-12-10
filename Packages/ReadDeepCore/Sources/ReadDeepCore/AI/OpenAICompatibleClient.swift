import Foundation

// =============================================================================
// BYOK OpenAI-compatible chat client — SPEC v0.2 §2.1.
//
// The client owns three things the app should not repeat: endpoint/body
// shaping, SSE framing (a chunk boundary is not a line boundary), and turning
// transport/HTTP failures into `LLMError`. It never touches the network
// directly, so the whole pipeline is testable with a scripted transport.
// =============================================================================

/// OpenAI-compatible chat client (BYOK). Streams SSE deltas.
public struct OpenAICompatibleClient: LLMClient {
    public let baseURL: URL
    public let apiKey: String
    public let transport: any LLMTransport

    public init(
        baseURL: URL,
        apiKey: String,
        transport: any LLMTransport = URLSessionTransport()
    ) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.transport = transport
    }

    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                await consume(request, into: continuation)
            }
            // Breaking out of the consumer loop (or otherwise terminating the
            // stream) must cancel the transport task, otherwise the URLSession
            // request keeps running to completion and the continuation leaks.
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - Transport consumption

    private func consume(
        _ request: ChatRequest,
        into continuation: AsyncThrowingStream<LLMStreamEvent, Error>.Continuation
    ) async {
        do {
            let urlRequest = try makeURLRequest(request)
            let parser = SSEParser()
            var buffer = Data()

            for try await event in transport.stream(urlRequest) {
                switch event {
                case let .response(statusCode):
                    guard statusCode == 200 else {
                        throw LLMHTTPErrorMapper.map(statusCode: statusCode) ?? .server(status: statusCode)
                    }
                case let .bytes(data):
                    buffer.append(data)
                    // Decode only complete lines; the tail stays buffered until
                    // the next chunk (replies are routinely split mid-line).
                    while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                        let lineData = buffer[buffer.startIndex..<newline]
                        buffer.removeSubrange(buffer.startIndex...newline)
                        guard let line = String(data: lineData, encoding: .utf8) else { continue }
                        switch parser.event(from: line) {
                        case .done:
                            continuation.finish()
                            return
                        case let .json(payload):
                            for output in Self.decode(payload) {
                                continuation.yield(output)
                            }
                        case nil:
                            continue
                        }
                    }
                }
            }
            // A stream that ends without `[DONE]` is a normal completion.
            continuation.finish()
        } catch {
            // A consumer-cancelled stream is already terminated; finishing with
            // an error there is a no-op, so map unconditionally.
            continuation.finish(throwing: Self.map(error))
        }
    }

    // MARK: - SSE payload decoding

    /// A payload that is not a chat chunk (bad JSON, a foreign event) is
    /// skipped, not fatal: one bad line must not kill a reply.
    private static func decode(_ payload: String) -> [LLMStreamEvent] {
        guard
            let data = payload.data(using: .utf8),
            let chunk = try? JSONDecoder().decode(Chunk.self, from: data)
        else {
            return []
        }
        var events: [LLMStreamEvent] = []
        if let content = chunk.choices?.first?.delta?.content {
            events.append(.delta(content))
        }
        if let usage = chunk.usage,
           let input = usage.promptTokens,
           let output = usage.completionTokens {
            events.append(.usage(.reported(input: input, output: output)))
        }
        return events
    }

    private struct Chunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable {
                let content: String?
            }

            let delta: Delta?
        }

        struct Usage: Decodable {
            let promptTokens: Int?
            let completionTokens: Int?

            enum CodingKeys: String, CodingKey {
                case promptTokens = "prompt_tokens"
                case completionTokens = "completion_tokens"
            }
        }

        let choices: [Choice]?
        let usage: Usage?
    }

    // MARK: - Request

    private func makeURLRequest(_ request: ChatRequest) throws -> URLRequest {
        var urlRequest = URLRequest(url: try Self.endpoint(for: baseURL))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.httpBody = try JSONEncoder().encode(Body(request))
        return urlRequest
    }

    /// `baseURL` + `chat/completions`, tolerating any number of trailing
    /// slashes. `https://host`, `https://host/` and `https://host/v1/` all work.
    static func endpoint(for baseURL: URL) throws -> URL {
        var text = baseURL.absoluteString
        while text.hasSuffix("/") {
            text.removeLast()
        }
        guard let url = URL(string: text + "/chat/completions") else {
            throw LLMError.invalidResponse("Invalid base URL: \(baseURL.absoluteString)")
        }
        return url
    }

    private struct Body: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }

        struct ResponseFormat: Encodable {
            let type: String
        }

        let model: String
        let messages: [Message]
        let stream: Bool
        let temperature: Double
        let maxTokens: Int
        let responseFormat: ResponseFormat?

        enum CodingKeys: String, CodingKey {
            case model
            case messages
            case stream
            case temperature
            case maxTokens = "max_tokens"
            case responseFormat = "response_format"
        }

        init(_ request: ChatRequest) {
            self.model = request.model
            self.messages = request.messages.map {
                Message(role: $0.role.rawValue, content: $0.content)
            }
            self.stream = true
            self.temperature = request.temperature
            self.maxTokens = request.maxTokens
            self.responseFormat = request.jsonMode ? ResponseFormat(type: "json_object") : nil
        }
    }

    // MARK: - Error mapping

    private static func map(_ error: Error) -> LLMError {
        if let mapped = error as? LLMError {
            return mapped
        }
        if error is CancellationError {
            return .cancelled
        }
        guard let urlError = error as? URLError else {
            return .network(String(describing: error))
        }
        switch urlError.code {
        case .cancelled:
            return .cancelled
        case .timedOut:
            return .timeout
        default:
            return .network(String(describing: urlError))
        }
    }
}
