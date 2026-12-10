import Foundation

// =============================================================================
// Networking surface — FROZEN for v0.2.
//
// Owner: lead. backend implements the concrete types; frontend injects them;
// tests fake the transport. Keep the signatures; bodies live in backend files.
//
// Why a transport protocol: the client must be testable without network and
// without URLProtocol tricks, and the app needs a scripted demo transport.
// =============================================================================

/// One item of a streaming HTTP exchange.
public enum TransportEvent: Sendable, Equatable {
    /// The response head arrived. Emitted exactly once, before any bytes.
    case response(statusCode: Int)
    /// A chunk of the response body. Chunk boundaries are arbitrary.
    case bytes(Data)
}

/// Minimal streaming HTTP transport. `URLSessionTransport` is the production
/// implementation; tests and the app's demo coach provide their own.
public protocol LLMTransport: Sendable {
    func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error>
}

public struct KeychainError: Error, Equatable, Sendable {
    public let status: Int32

    public init(status: Int32) {
        self.status = status
    }
}
