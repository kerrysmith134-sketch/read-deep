import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.7 — CardDraftValidator
//
// Accepted fields are emitted in canonical order
// (expression, judgment, evidence, openQuestion, transfer).
// Dropped (in input order) with a parallel reason string:
//   empty:<key>          text.trimmed.isEmpty
//   no_source:<key>      sourceTurnIDs.isEmpty
//   invalid_source:<key> an id is not a user turn of this session
//   duplicate:<key>      the key was already accepted
// Text is never rewritten.
//
// contentHash = lowercase 64-char SHA-256 of the canonical five-field JSON;
// sensitive to any field, insensitive to id/title/version.
// =============================================================================

@Suite("CardDraftValidator")
struct CardDraftValidatorTests {
    private let validator = CardDraftValidator()

    // Stored, not computed: each computed property would mint fresh UUIDs and
    // break source-turn identity between the payload and the session.
    private let userTurn1 = makeTurn(role: .user, content: "u1")
    private let assistantTurn = makeTurn(role: .assistant, content: "a1")
    private let userTurn2 = makeTurn(role: .user, content: "u2")

    private var sessionTurns: [TurnSnapshot] {
        [userTurn1, assistantTurn, userTurn2]
    }

    private func field(
        _ key: CardFieldKey,
        _ text: String,
        sources: [UUID]
    ) -> CardDraftField {
        CardDraftField(key: key, text: text, sourceTurnIDs: sources)
    }

    // MARK: - Canonical order

    @Test("accepted fields come out in canonical order regardless of input order")
    func canonicalOrder() {
        let payload = CardDraftPayload(fields: [
            field(.transfer, "迁移", sources: [userTurn2.id]),
            field(.evidence, "依据", sources: [userTurn1.id]),
            field(.expression, "表达", sources: [userTurn1.id]),
            field(.openQuestion, "疑问", sources: [userTurn2.id]),
            field(.judgment, "判断", sources: [userTurn1.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.accepted.map(\.key) == [.expression, .judgment, .evidence, .openQuestion, .transfer])
        #expect(result.accepted.map(\.text) == ["表达", "判断", "依据", "疑问", "迁移"])
        #expect(result.dropped.isEmpty)
        #expect(result.reasons.isEmpty)
    }

    @Test("field text is never rewritten")
    func textNotRewritten() {
        let text = "  保留我原本的空格和换行\n第二行  "
        let payload = CardDraftPayload(fields: [
            field(.expression, text, sources: [userTurn1.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.accepted.first?.text == text)
    }

    // MARK: - Empty text

    @Test("an empty text field is dropped with empty:<key>")
    func emptyTextDropped() {
        let payload = CardDraftPayload(fields: [
            field(.evidence, "", sources: [userTurn1.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.dropped.map(\.key) == [.evidence])
        #expect(result.reasons == ["empty:evidence"])
    }

    @Test("a whitespace-only text field counts as empty")
    func whitespaceTextDropped() {
        let payload = CardDraftPayload(fields: [
            field(.judgment, "   \n\t ", sources: [userTurn1.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.reasons == ["empty:judgment"])
    }

    // MARK: - Sources

    @Test("a field without source turns is dropped with no_source:<key>")
    func noSourceDropped() {
        let payload = CardDraftPayload(fields: [
            field(.openQuestion, "疑问", sources: []),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.reasons == ["no_source:openQuestion"])
    }

    @Test("a source id outside the session is dropped with invalid_source:<key>")
    func unknownSourceDropped() {
        let payload = CardDraftPayload(fields: [
            field(.expression, "表达", sources: [UUID()]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.reasons == ["invalid_source:expression"])
    }

    @Test("a source pointing at an assistant turn is dropped with invalid_source:<key>")
    func assistantSourceDropped() {
        let payload = CardDraftPayload(fields: [
            field(.transfer, "迁移", sources: [assistantTurn.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.reasons == ["invalid_source:transfer"])
    }

    @Test("one bad source poisons the whole field")
    func mixedSourcesDropped() {
        let payload = CardDraftPayload(fields: [
            field(.expression, "表达", sources: [userTurn1.id, assistantTurn.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.reasons == ["invalid_source:expression"])
    }

    // MARK: - Duplicates

    @Test("a duplicate key after an accepted field is dropped with duplicate:<key>")
    func duplicateDropped() {
        let payload = CardDraftPayload(fields: [
            field(.expression, "第一次", sources: [userTurn1.id]),
            field(.expression, "第二次", sources: [userTurn2.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.accepted.map(\.text) == ["第一次"])
        #expect(result.dropped.map(\.text) == ["第二次"])
        #expect(result.reasons == ["duplicate:expression"])
    }

    @Test("a duplicate key is accepted when the first copy was dropped")
    func duplicateAfterDropAccepted() {
        let payload = CardDraftPayload(fields: [
            field(.expression, "", sources: [userTurn1.id]), // dropped: empty
            field(.expression, "有效表达", sources: [userTurn2.id]),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.accepted.map(\.text) == ["有效表达"])
        #expect(result.reasons == ["empty:expression"])
    }

    // MARK: - Dropped/reasons alignment

    @Test("dropped fields and reasons follow the input order one-to-one")
    func droppedOrder() {
        let payload = CardDraftPayload(fields: [
            field(.transfer, "", sources: [userTurn1.id]),                 // empty:transfer
            field(.judgment, "判断", sources: []),                          // no_source:judgment
            field(.evidence, "依据", sources: [UUID()]),                    // invalid_source:evidence
            field(.expression, "表达", sources: [userTurn1.id]),            // accepted
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.dropped.map(\.key) == [.transfer, .judgment, .evidence])
        #expect(result.reasons == ["empty:transfer", "no_source:judgment", "invalid_source:evidence"])
        #expect(result.accepted.map(\.key) == [.expression])
    }

    @Test("every field can be dropped without losing the parallel arrays")
    func everythingDropped() {
        let payload = CardDraftPayload(fields: [
            field(.expression, "", sources: []),
            field(.judgment, "  ", sources: []),
        ])
        let result = validator.validate(draft: payload, sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.dropped.count == 2)
        #expect(result.reasons.count == 2)
    }

    @Test("an empty draft validates to empty results")
    func emptyDraft() {
        let result = validator.validate(draft: CardDraftPayload(fields: []), sessionTurns: sessionTurns)
        #expect(result.accepted.isEmpty)
        #expect(result.dropped.isEmpty)
        #expect(result.reasons.isEmpty)
    }

    // MARK: - contentHash

    @Test("contentHash is a lowercase 64-character hex digest")
    func contentHashShape() {
        let hash = validator.contentHash(of: makeCard())
        #expect(hash.count == 64)
        #expect(hash == hash.lowercased())
        let isHex = hash.allSatisfy(\.isHexDigit)
        #expect(isHex)
    }

    @Test("contentHash is stable and ignores id, title and version")
    func contentHashStable() {
        let a = makeCard(version: 1)
        let b = makeCard(title: "另一个标题", version: 9)
        #expect(validator.contentHash(of: a) == validator.contentHash(of: a))
        #expect(validator.contentHash(of: a) == validator.contentHash(of: b))
    }

    @Test("contentHash changes when any of the five fields changes")
    func contentHashSensitive() {
        let base = makeCard()
        let baseHash = validator.contentHash(of: base)

        var changed = base
        changed.expression = "换一种表达"
        #expect(validator.contentHash(of: changed) != baseHash)

        changed = base
        changed.judgment = "换一个判断"
        #expect(validator.contentHash(of: changed) != baseHash)

        changed = base
        changed.evidence = "换一个依据"
        #expect(validator.contentHash(of: changed) != baseHash)

        changed = base
        changed.openQuestion = "换一个疑问"
        #expect(validator.contentHash(of: changed) != baseHash)

        changed = base
        changed.transfer = "换一个迁移"
        #expect(validator.contentHash(of: changed) != baseHash)
    }

    @Test("contentHash is sensitive to whitespace-only edits")
    func contentHashWhitespaceSensitive() {
        var changed = makeCard()
        changed.judgment = "我的判断 "
        #expect(validator.contentHash(of: changed) != validator.contentHash(of: makeCard()))
    }
}
