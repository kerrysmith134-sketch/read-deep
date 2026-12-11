import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// URLSessionTransport over a stubbed URLProtocol: the real URLSession code path
// (request → response head → body chunks) without any network access.
// =============================================================================

@Suite("URLSessionTransport integration", .serialized)
struct URLSessionTransportIntegrationTests {
    @Test("reports the status and the body bytes")
    func statusAndBytes() async throws {
        StubURLProtocol.handler = { request in
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
            return (200, Data("data: {\"a\":1}\n\ndata: [DONE]\n\n".utf8))
        }
        defer { StubURLProtocol.handler = nil }

        let transport = makeTransport()
        var request = URLRequest(url: URL(string: "https://stub.test/chat/completions")!)
        request.httpMethod = "POST"
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        var status: Int?
        var body = Data()
        for try await event in transport.stream(request) {
            switch event {
            case let .response(code): status = code
            case let .bytes(data): body.append(data)
            }
        }

        #expect(status == 200)
        let text = String(decoding: body, as: UTF8.self)
        #expect(text.contains("data: {\"a\":1}"))
        #expect(text.contains("[DONE]"))
    }

    @Test("non-200 responses are surfaced, not thrown by the transport")
    func nonSuccessStatus() async throws {
        StubURLProtocol.handler = { _ in (401, Data("unauthorized".utf8)) }
        defer { StubURLProtocol.handler = nil }

        let transport = makeTransport()
        var statuses: [Int] = []
        for try await event in transport.stream(
            URLRequest(url: URL(string: "https://stub.test/chat/completions")!)
        ) {
            if case let .response(code) = event { statuses.append(code) }
        }
        #expect(statuses == [401])
    }

    @Test("transport errors propagate to the caller")
    func transportError() async {
        StubURLProtocol.handler = { _ in throw URLError(.timedOut) }
        defer { StubURLProtocol.handler = nil }

        let transport = makeTransport()
        await #expect(throws: URLError.self) {
            for try await _ in transport.stream(
                URLRequest(url: URL(string: "https://stub.test/chat/completions")!)
            ) {}
        }
    }

    private func makeTransport() -> URLSessionTransport {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSessionTransport(session: URLSession(configuration: configuration))
    }
}

/// Serves a canned response for any request; no sockets involved.
private final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (status, data) = try handler(request)
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://stub.test")!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
