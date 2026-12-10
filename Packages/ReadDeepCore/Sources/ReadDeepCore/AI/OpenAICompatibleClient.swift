import Foundation

// STUB — implemented by the backend agent (SPEC v0.2 §2).
// Signatures are frozen; replace the bodies.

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
            continuation.finish(throwing: CoreError.notImplemented("OpenAICompatibleClient.stream"))
        }
    }
}
