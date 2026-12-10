import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC-v0.2 §2.2 / §4 — URLSessionTransport
//
// Construction and conformance only. No test here calls `stream(_:)`, so the
// suite cannot open a socket even by accident; the HTTP behaviour is covered
// through `FakeTransport` in OpenAICompatibleClientTests and by integration
// work outside this suite.
// =============================================================================

/// Compile-time proof that a value can cross an isolation boundary, i.e. that
/// it satisfies the `Sendable` half of `LLMTransport`.
private func requireSendable<T: Sendable>(_ value: T) -> T {
    value
}

@Suite("URLSessionTransport")
struct URLSessionTransportTests {
    @Test("it constructs with no arguments and satisfies LLMTransport")
    func defaultConstruction() {
        let transport = URLSessionTransport()
        let erased: any LLMTransport = transport
        #expect(String(describing: type(of: erased)) == "URLSessionTransport")
    }

    @Test("a custom session can be injected")
    func customSession() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        let session = URLSession(configuration: configuration)
        let transport = URLSessionTransport(session: session)
        let erased: any LLMTransport = transport
        #expect(String(describing: type(of: erased)) == "URLSessionTransport")
    }

    @Test("it is Sendable and therefore legal inside the client")
    func sendableConformance() {
        let transport = requireSendable(URLSessionTransport(session: .shared))
        let client = OpenAICompatibleClient(
            baseURL: URL(string: "https://api.example.com") ?? URL(fileURLWithPath: "/"),
            apiKey: "sk-test-key",
            transport: transport
        )
        #expect(client.apiKey == "sk-test-key")
    }

    @Test("the client's default transport is URLSessionTransport")
    func clientDefaultTransport() {
        let client = OpenAICompatibleClient(
            baseURL: URL(string: "https://api.example.com") ?? URL(fileURLWithPath: "/"),
            apiKey: "sk-test-key"
        )
        #expect(String(describing: type(of: client.transport)) == "URLSessionTransport")
    }
}
