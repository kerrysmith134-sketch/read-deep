import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/SSEParser")
struct SSEParserTests {
    let parser = SSEParser()

    @Test("blank lines and comments are ignored")
    func blankAndComment() {
        #expect(parser.event(from: "") == nil)
        #expect(parser.event(from: "   ") == nil)
        #expect(parser.event(from: ": keep-alive") == nil)
        #expect(parser.event(from: "\t") == nil)
    }

    @Test("metadata lines are ignored")
    func metadata() {
        #expect(parser.event(from: "event: message") == nil)
        #expect(parser.event(from: "id: 42") == nil)
        #expect(parser.event(from: "retry: 1000") == nil)
        #expect(parser.event(from: "foo: bar") == nil)
        #expect(parser.event(from: "not-an-sse-line") == nil)
    }

    @Test("data payload is trimmed and returned as json")
    func jsonPayload() {
        #expect(parser.event(from: "data: {\"a\":1}") == .json("{\"a\":1}"))
        #expect(parser.event(from: "data:{\"a\":1}") == .json("{\"a\":1}"))
        #expect(parser.event(from: "  data:   {\"delta\":\"你好\"}  ") == .json("{\"delta\":\"你好\"}"))
    }

    @Test("DONE terminates the stream")
    func done() {
        #expect(parser.event(from: "data: [DONE]") == .done)
        #expect(parser.event(from: "data:[DONE]") == .done)
        #expect(parser.event(from: "data:  [DONE]  ") == .done)
    }

    @Test("empty data payloads are ignored")
    func emptyPayload() {
        #expect(parser.event(from: "data:") == nil)
        #expect(parser.event(from: "data:   ") == nil)
    }

    @Test("payload keeps inner spacing and newlines are trimmed at the edges")
    func payloadFidelity() {
        let payload = "{\"choices\":[{\"delta\":{\"content\":\"a b\"}}]}"
        #expect(parser.event(from: "data: \(payload)\n") == .json(payload))
    }
}

@Suite("Backend/LLMHTTPErrorMapper")
struct LLMHTTPErrorMapperTests {
    @Test("auth and quota codes map to typed errors")
    func authAndQuota() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 401) == .unauthorized)
        #expect(LLMHTTPErrorMapper.map(statusCode: 402) == .insufficientBalance)
        #expect(LLMHTTPErrorMapper.map(statusCode: 429) == .rateLimited)
    }

    @Test("5xx maps to server with the status")
    func server() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 500) == .server(status: 500))
        #expect(LLMHTTPErrorMapper.map(statusCode: 503) == .server(status: 503))
        #expect(LLMHTTPErrorMapper.map(statusCode: 599) == .server(status: 599))
    }

    @Test("other codes have no mapping")
    func others() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 200) == nil)
        #expect(LLMHTTPErrorMapper.map(statusCode: 400) == nil)
        #expect(LLMHTTPErrorMapper.map(statusCode: 404) == nil)
        #expect(LLMHTTPErrorMapper.map(statusCode: 600) == nil)
        #expect(LLMHTTPErrorMapper.map(statusCode: 0) == nil)
    }
}
