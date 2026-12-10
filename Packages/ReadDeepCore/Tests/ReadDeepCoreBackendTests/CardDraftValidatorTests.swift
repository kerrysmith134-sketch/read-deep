import CryptoKit
import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/CardDraftValidator")
struct CardDraftValidatorTests {
    let validator = CardDraftValidator()
    let userTurn = Fixtures.userTurn("我觉得叙述者在隐瞒")   // fixed id per instance
    let assistantTurn = Fixtures.assistantTurn("哪里让你这么觉得？")

    private var sessionTurns: [TurnSnapshot] { [userTurn, assistantTurn] }

    private func field(
        _ key: CardFieldKey,
        _ text: String,
        _ sources: [UUID]
    ) -> CardDraftField {
        CardDraftField(key: key, text: text, sourceTurnIDs: sources)
    }

    @Test("accepted fields come back in canonical order")
    func canonicalOrder() {
        let draft = CardDraftPayload(fields: [
            field(.transfer, "迁移", [userTurn.id]),
            field(.judgment, "判断", [userTurn.id]),
            field(.expression, "表达", [userTurn.id]),
            field(.openQuestion, "疑问", [userTurn.id]),
            field(.evidence, "依据", [userTurn.id]),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.map(\.key) == [.expression, .judgment, .evidence, .openQuestion, .transfer])
        #expect(result.dropped.isEmpty)
        #expect(result.reasons.isEmpty)
    }

    @Test("blank text is dropped with empty:<key>")
    func emptyText() {
        let draft = CardDraftPayload(fields: [
            field(.judgment, "  \n ", [userTurn.id]),
            field(.expression, "表达", [userTurn.id]),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.map(\.key) == [.expression])
        #expect(result.dropped.map(\.key) == [.judgment])
        #expect(result.reasons == ["empty:judgment"])
    }

    @Test("no source turns is dropped with no_source:<key>")
    func noSource() {
        let draft = CardDraftPayload(fields: [
            field(.evidence, "依据", []),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.reasons == ["no_source:evidence"])
    }

    @Test("a source outside the session is invalid")
    func unknownSource() {
        let draft = CardDraftPayload(fields: [
            field(.expression, "表达", [UUID()]),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.reasons == ["invalid_source:expression"])
    }

    @Test("an assistant turn is not a valid source")
    func assistantSource() {
        let draft = CardDraftPayload(fields: [
            field(.judgment, "判断", [assistantTurn.id]),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.reasons == ["invalid_source:judgment"])
    }

    @Test("mixed valid and invalid sources drop the field")
    func mixedSources() {
        let draft = CardDraftPayload(fields: [
            field(.evidence, "依据", [userTurn.id, assistantTurn.id]),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.reasons == ["invalid_source:evidence"])
    }

    @Test("the same key twice drops the later one as duplicate")
    func duplicateKey() {
        let draft = CardDraftPayload(fields: [
            field(.expression, "第一版", [userTurn.id]),
            field(.expression, "第二版", [userTurn.id]),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.count == 1)
        #expect(result.accepted.first?.text == "第一版")
        #expect(result.reasons == ["duplicate:expression"])
    }

    @Test("dropped fields keep input order and reasons stay aligned")
    func droppedOrdering() {
        let draft = CardDraftPayload(fields: [
            field(.transfer, "  ", [userTurn.id]),
            field(.expression, "表达", []),
            field(.evidence, "依据", [assistantTurn.id]),
            field(.judgment, "判断", [userTurn.id]),
        ])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.map(\.key) == [.judgment])
        #expect(result.dropped.map(\.key) == [.transfer, .expression, .evidence])
        #expect(result.reasons == ["empty:transfer", "no_source:expression", "invalid_source:evidence"])
    }

    @Test("text is never rewritten")
    func textPreserved() {
        let text = "  保留 原样 的空格与标点。  "
        let draft = CardDraftPayload(fields: [field(.expression, text, [userTurn.id])])
        let result = validator.validate(draft: draft, sessionTurns: sessionTurns)
        #expect(result.accepted.first?.text == text)
    }

    @Test("content hash is lowercase sha-256 in canonical key order")
    func contentHash() {
        let card = CardSnapshot(
            title: "标题不参与哈希",
            expression: "expression",
            judgment: "judgment",
            evidence: "evidence",
            openQuestion: "open",
            transfer: "transfer",
            version: 7
        )
        let canonical = "{\"expression\":\"expression\",\"judgment\":\"judgment\","
            + "\"evidence\":\"evidence\",\"openQuestion\":\"open\",\"transfer\":\"transfer\"}"
        let expected = SHA256.hash(data: Data(canonical.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        #expect(validator.contentHash(of: card) == expected)
        #expect(validator.contentHash(of: card).count == 64)
    }

    @Test("hash ignores id, title and version")
    func hashIdentity() {
        let first = CardSnapshot(title: "A", expression: "e", judgment: "j", evidence: "v", openQuestion: "q", transfer: "t", version: 1)
        let second = CardSnapshot(title: "B", expression: "e", judgment: "j", evidence: "v", openQuestion: "q", transfer: "t", version: 9)
        #expect(validator.contentHash(of: first) == validator.contentHash(of: second))
    }

    @Test("changing any of the five fields changes the hash")
    func hashSensitivity() {
        let base = CardSnapshot(expression: "e", judgment: "j", evidence: "v", openQuestion: "q", transfer: "t")
        let variants = [
            CardSnapshot(expression: "e2", judgment: "j", evidence: "v", openQuestion: "q", transfer: "t"),
            CardSnapshot(expression: "e", judgment: "j2", evidence: "v", openQuestion: "q", transfer: "t"),
            CardSnapshot(expression: "e", judgment: "j", evidence: "v2", openQuestion: "q", transfer: "t"),
            CardSnapshot(expression: "e", judgment: "j", evidence: "v", openQuestion: "q2", transfer: "t"),
            CardSnapshot(expression: "e", judgment: "j", evidence: "v", openQuestion: "q", transfer: "t2"),
        ]
        let baseHash = validator.contentHash(of: base)
        for variant in variants {
            #expect(validator.contentHash(of: variant) != baseHash)
        }
    }

    @Test("quotes and newlines are encoded, not concatenated ambiguously")
    func hashEscaping() {
        let tricky = CardSnapshot(expression: "a\"b", judgment: "c\nd", evidence: "e", openQuestion: "f", transfer: "g")
        let other = CardSnapshot(expression: "a", judgment: "b\",\"judgment\":\"c\nd", evidence: "e", openQuestion: "f", transfer: "g")
        #expect(validator.contentHash(of: tricky) != validator.contentHash(of: other))
    }
}
