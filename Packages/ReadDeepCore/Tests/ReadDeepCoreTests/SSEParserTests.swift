import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.9 — SSEParser.event(from:)
//
// - trim; blank lines and comment lines (":") -> nil
// - "data:" prefix (optionally followed by one space) -> payload trimmed:
//     "[DONE]" -> .done; empty -> nil; otherwise .json(payload)
// - event:/id:/retry: lines -> nil
// =============================================================================

@Suite("SSEParser")
struct SSEParserTests {
    private let parser = SSEParser()

    @Test("data lines carry a JSON payload")
    func dataJSON() {
        #expect(parser.event(from: "data: {\"a\":1}") == .json("{\"a\":1}"))
    }

    @Test("data lines work without the space after the colon")
    func dataJSONNoSpace() {
        #expect(parser.event(from: "data:{\"a\":1}") == .json("{\"a\":1}"))
    }

    @Test("the [DONE] sentinel maps to done")
    func doneSentinel() {
        #expect(parser.event(from: "data: [DONE]") == .done)
        #expect(parser.event(from: "data:[DONE]") == .done)
    }

    @Test("blank lines are ignored")
    func blankLines() {
        #expect(parser.event(from: "") == nil)
        #expect(parser.event(from: "   ") == nil)
        #expect(parser.event(from: "\t") == nil)
    }

    @Test("the whole line is trimmed before parsing")
    func lineTrimmed() {
        #expect(parser.event(from: "  data: {\"a\":1}  ") == .json("{\"a\":1}"))
    }

    @Test("the payload is trimmed")
    func payloadTrimmed() {
        #expect(parser.event(from: "data:    {\"a\":1}   ") == .json("{\"a\":1}"))
    }

    @Test("an empty data payload is ignored")
    func emptyPayload() {
        #expect(parser.event(from: "data:") == nil)
        #expect(parser.event(from: "data:   ") == nil)
    }

    @Test("comment lines are ignored")
    func comments() {
        #expect(parser.event(from: ": keep-alive") == nil)
        #expect(parser.event(from: ":") == nil)
    }

    @Test("event metadata lines are ignored")
    func eventLine() {
        #expect(parser.event(from: "event: message") == nil)
        #expect(parser.event(from: "event:") == nil)
    }

    @Test("id metadata lines are ignored")
    func idLine() {
        #expect(parser.event(from: "id: 42") == nil)
        #expect(parser.event(from: "id:") == nil)
    }

    @Test("retry metadata lines are ignored")
    func retryLine() {
        #expect(parser.event(from: "retry: 1000") == nil)
    }

    @Test("lines with no known prefix are ignored")
    func unknownPrefix() {
        #expect(parser.event(from: "hello world") == nil)
        #expect(parser.event(from: "data{\"a\":1}") == nil)
    }

    @Test("the parser is stateless and repeatable")
    func stateless() {
        #expect(parser.event(from: "data: {\"a\":1}") == .json("{\"a\":1}"))
        #expect(parser.event(from: "data: {\"a\":1}") == .json("{\"a\":1}"))
        #expect(SSEParser().event(from: "data: [DONE]") == .done)
    }
}
