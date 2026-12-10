import Foundation
import Testing

@testable import ReadDeepCore

// SPEC v0.2 §4: do not hit the network. The transport is only guaranteed to be
// constructible and to satisfy the protocol; byte-level behaviour is covered by
// the client's fake transport and left to integration.
@Suite("Backend/URLSessionTransport")
struct URLSessionTransportTests {
    private func requireSendable<T: Sendable>(_ value: T) -> T { value }

    @Test("default transport conforms to LLMTransport")
    func defaultInit() {
        let transport: any LLMTransport = URLSessionTransport()
        #expect(type(of: transport) == URLSessionTransport.self)
    }

    @Test("custom session is accepted and the transport is Sendable")
    func customSession() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        let transport = URLSessionTransport(session: URLSession(configuration: configuration))
        _ = requireSendable(transport)
    }
}
