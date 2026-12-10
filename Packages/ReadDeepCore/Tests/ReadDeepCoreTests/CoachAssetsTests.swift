import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §5 — generated coach assets
//
// CoachMoveAssets.json must decode to exactly 110 moves: 6 profiles x 15 plus
// 20 "any" moves; unique ids; every stage in the six-stage enum or the bank
// values "any"/"orient"; every id and move text non-empty.
// =============================================================================

@Suite("CoachAssets")
struct CoachAssetsTests {
    private func decodedBank() throws -> [CoachMove] {
        let data = Data(CoachMoveAssets.json.utf8)
        return try JSONDecoder().decode([CoachMove].self, from: data)
    }

    @Test("the embedded bank decodes to 110 moves")
    func decodesTo110() throws {
        let moves = try decodedBank()
        #expect(moves.count == 110)
        #expect(CoachMoveAssets.count == 110)
    }

    @Test("the bank version is 0.1")
    func bankVersion() {
        #expect(CoachMoveAssets.bankVersion == "0.1")
    }

    @Test("genre distribution is six profiles with 15 each plus 20 any")
    func genreDistribution() throws {
        let moves = try decodedBank()
        let counts = Dictionary(grouping: moves, by: \.genre).mapValues(\.count)
        for genre in GenreProfile.allCases {
            let key = genre.rawValue
            #expect(counts[key] == 15, "expected 15 \(key), got \(counts[key] ?? 0)")
        }
        #expect(counts["any"] == 20)
        #expect(moves.count == 15 * 6 + 20)
    }

    @Test("ids are unique and non-empty")
    func uniqueIDs() throws {
        let moves = try decodedBank()
        #expect(Set(moves.map(\.id)).count == moves.count)
        let idsNonEmpty = moves.allSatisfy { !$0.id.isEmpty }
        #expect(idsNonEmpty)
    }

    @Test("every stage is a reading stage or a documented bank value")
    func stageVocabulary() throws {
        let moves = try decodedBank()
        let allowed = Set(ReadingStage.allCases.map(\.rawValue) + ["any", "orient"])
        for move in moves {
            #expect(allowed.contains(move.stage), "unexpected stage \(move.stage) on \(move.id)")
        }
    }

    @Test("every move carries a non-empty move text")
    func moveTextNonEmpty() throws {
        let moves = try decodedBank()
        let movesNonEmpty = moves.allSatisfy { !$0.move.isEmpty }
        #expect(movesNonEmpty)
    }

    @Test("decoding is stable across repeated reads")
    func stableDecoding() throws {
        #expect(try decodedBank() == decodedBank())
    }
}
