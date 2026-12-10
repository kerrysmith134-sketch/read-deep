import Foundation

@testable import ReadDeepCore

// Fakes for the v0.2 BYOK networking layer. No network, no URLProtocol tricks:
// the client only ever sees `LLMTransport`, so a scripted replay is enough.

/// Replays one script per `stream` call and records the requests it received.
final class FakeTransport: LLMTransport, @unchecked Sendable {
    struct Script {
        var events: [TransportEvent]
        var error: Error?

        init(events: [TransportEvent] = [], error: Error? = nil) {
            self.events = events
            self.error = error
        }

        /// A 200 response carrying one body chunk.
        init(raw: String, error: Error? = nil) {
            self.init(events: [.response(statusCode: 200), .bytes(Data(raw.utf8))], error: error)
        }
    }

    private let lock = NSLock()
    private var scripts: [Script]
    private var recorded: [URLRequest] = []

    init(_ scripts: [Script]) {
        self.scripts = scripts
    }

    convenience init(raw: String) {
        self.init([Script(raw: raw)])
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error> {
        lock.lock()
        recorded.append(request)
        let script = scripts.isEmpty ? Script() : scripts.removeFirst()
        lock.unlock()

        return AsyncThrowingStream { continuation in
            for event in script.events {
                continuation.yield(event)
            }
            if let error = script.error {
                continuation.finish(throwing: error)
            } else {
                continuation.finish()
            }
        }
    }
}

/// Sends a response and one delta, then keeps the stream open until the
/// consumer cancels it. Used to prove cancellation reaches the transport.
final class HangingTransport: LLMTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var didTerminate = false

    var terminated: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didTerminate
    }

    func stream(_ request: URLRequest) -> AsyncThrowingStream<TransportEvent, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(.response(statusCode: 200))
            continuation.yield(.bytes(Data("data: {\"choices\":[{\"delta\":{\"content\":\"A\"}}]}\n\n".utf8)))
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.didTerminate = true
                self.lock.unlock()
            }
        }
    }
}

/// Drains a client stream into an array; convenience for assertions.
enum StreamProbe {
    static func events(_ client: any LLMClient, _ request: ChatRequest) async throws -> [LLMStreamEvent] {
        var result: [LLMStreamEvent] = []
        for try await event in client.stream(request) {
            result.append(event)
        }
        return result
    }

    static func failure(_ client: any LLMClient, _ request: ChatRequest) async -> Error? {
        do {
            for try await _ in client.stream(request) {}
            return nil
        } catch {
            return error
        }
    }
}

/// Polls a predicate so cancellation assertions stay timing-tolerant.
func waitUntil(
    timeout: TimeInterval = 2,
    _ condition: @escaping @Sendable () -> Bool
) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
    return condition()
}

func isNetworkFailure(_ error: Error?) -> Bool {
    guard case .network? = error as? LLMError else { return false }
    return true
}
