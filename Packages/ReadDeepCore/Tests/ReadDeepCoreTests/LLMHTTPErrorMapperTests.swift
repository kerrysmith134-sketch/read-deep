import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.10 — LLMHTTPErrorMapper.map(statusCode:)
//
// 401 -> unauthorized, 402 -> insufficientBalance, 429 -> rateLimited,
// 500...599 -> server(status:), anything else -> nil.
// =============================================================================

@Suite("LLMHTTPErrorMapper")
struct LLMHTTPErrorMapperTests {
    @Test("401 maps to unauthorized")
    func unauthorized() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 401) == .unauthorized)
    }

    @Test("402 maps to insufficientBalance")
    func insufficientBalance() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 402) == .insufficientBalance)
    }

    @Test("429 maps to rateLimited")
    func rateLimited() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 429) == .rateLimited)
    }

    @Test("500 maps to server(500)")
    func server500() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 500) == .server(status: 500))
    }

    @Test("the whole 5xx range maps to server(status:)")
    func serverRange() {
        for status in [501, 502, 503, 504, 505, 599] {
            #expect(LLMHTTPErrorMapper.map(statusCode: status) == .server(status: status), "status \(status)")
        }
    }

    @Test("2xx and redirects are not errors")
    func successAndRedirect() {
        for status in [200, 201, 204, 301, 302, 304] {
            #expect(LLMHTTPErrorMapper.map(statusCode: status) == nil, "status \(status)")
        }
    }

    @Test("other 4xx codes are not mapped")
    func otherClientErrors() {
        for status in [400, 403, 404, 408, 418, 422, 425] {
            #expect(LLMHTTPErrorMapper.map(statusCode: status) == nil, "status \(status)")
        }
    }

    @Test("codes outside the 5xx range are not server errors")
    func outsideRange() {
        #expect(LLMHTTPErrorMapper.map(statusCode: 499) == nil)
        #expect(LLMHTTPErrorMapper.map(statusCode: 600) == nil)
        #expect(LLMHTTPErrorMapper.map(statusCode: 0) == nil)
        #expect(LLMHTTPErrorMapper.map(statusCode: -1) == nil)
    }
}
