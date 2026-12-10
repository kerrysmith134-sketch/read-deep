import Foundation

// STUB — implemented by the backend agent (SPEC v0.2 §2).
// Signatures are frozen; replace the bodies.

/// Production transport backed by `URLSession`.
public struct URLSessionTransport: LLMTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: CoreError.notImplemented("URLSessionTransport"))
        }
    }
}
