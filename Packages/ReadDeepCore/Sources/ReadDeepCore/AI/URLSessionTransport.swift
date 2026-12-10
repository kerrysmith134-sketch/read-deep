import Foundation

// =============================================================================
// Production `LLMTransport` — SPEC v0.2 §2.2.
//
// `URLSession.AsyncBytes` delivers one byte at a time, so the transport
// re-batches them before handing them to the client: the SSE consumer wants
// lines, not bytes, and one wakeup per byte is wasteful on device.
// =============================================================================

/// Production transport backed by `URLSession`.
public struct URLSessionTransport: LLMTransport {
    /// Upper bound for one `.bytes` event. Small bodies are forwarded as-is.
    private static let chunkSize = 4 * 1024

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        throw URLError(.badServerResponse)
                    }
                    continuation.yield(.response(statusCode: http.statusCode))

                    var buffer = Data()
                    buffer.reserveCapacity(Self.chunkSize)
                    for try await byte in bytes {
                        buffer.append(byte)
                        if buffer.count >= Self.chunkSize {
                            continuation.yield(.bytes(buffer))
                            buffer.removeAll(keepingCapacity: true)
                        }
                    }
                    if !buffer.isEmpty {
                        continuation.yield(.bytes(buffer))
                    }
                    continuation.finish()
                } catch {
                    // Transport errors are mapped by the client (SPEC §2.1.6).
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
