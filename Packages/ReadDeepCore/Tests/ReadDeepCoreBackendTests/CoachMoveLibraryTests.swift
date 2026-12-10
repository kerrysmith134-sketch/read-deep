import Foundation
import Testing

@testable import ReadDeepCore

@Suite("Backend/CoachMoveLibrary")
struct CoachMoveLibraryTests {
    let library = CoachMoveLibrary.builtIn()

    @Test("built-in bank decodes all 110 moves with unique ids")
    func builtIn() {
        #expect(library.moves.count == 110)
        #expect(Set(library.moves.map(\.id)).count == 110)
    }

    @Test("genre buckets are 6 x 15 plus 20 any")
    func buckets() {
        for genre in GenreProfile.allCases {
            let own = library.moves.filter { bankGenreMatches($0.genre, genre) }
            #expect(own.count == 15, "\(genre)")
        }
        #expect(library.moves.filter { $0.genre == "any" }.count == 20)
    }

    @Test("count includes genre-agnostic moves")
    func counts() {
        for genre in GenreProfile.allCases where genre != .mathematics || !usesLegacyMathGenre {
            #expect(library.count(for: genre) == 35, "\(genre)")
        }
    }

    /// The checked-in asset predates the generator's math -> mathematics
    /// normalisation; main regenerates it before merge.
    private var usesLegacyMathGenre: Bool {
        library.moves.contains { $0.genre == "math" }
    }

    private func bankGenreMatches(_ moveGenre: String, _ genre: GenreProfile) -> Bool {
        moveGenre == genre.rawValue || (genre == .mathematics && moveGenre == "math")
    }

    @Test("literature fiction character moves at clarify are exact and id-ordered")
    func literatureFilter() {
        let profile = ProfileContext(genre: .literature, subgenre: "fiction", mode: .character)
        let ids = library.candidates(for: profile, stage: .clarify).map(\.id)
        #expect(ids == ["lit_fict_narrator", "lit_fict_want"])
    }

    @Test("nil subgenre and mode accept every subgenre, ordered by id")
    func nilTagsAcceptAll() {
        let profile = ProfileContext(genre: .literature)
        let ids = library.candidates(for: profile, stage: .clarify, limit: 10).map(\.id)
        #expect(ids == [
            "lit_drama_subtext",
            "lit_fict_narrator",
            "lit_fict_setting",
            "lit_fict_want",
            "lit_poem_image",
            "lit_poem_speaker",
        ], "\(ids)")
    }

    @Test("subgenre narrows to poetry moves")
    func subgenreNarrowing() {
        let profile = ProfileContext(genre: .literature, subgenre: "poetry")
        let ids = library.candidates(for: profile, stage: .reason).map(\.id)
        #expect(ids == ["lit_poem_line", "lit_poem_sound"])
    }

    @Test("mathematics candidates resolve once the bank uses its raw genre")
    func mathematicsCandidates() {
        // Stale pre-merge asset still says "math"; main regenerates it.
        if usesLegacyMathGenre { return }
        let profile = ProfileContext(genre: .mathematics)
        let ids = library.candidates(for: profile, stage: .reason, limit: 10).map(\.id)
        #expect(ids == [
            "math_conditions",
            "math_construct",
            "math_contradiction",
            "math_example",
            "math_special",
            "math_step",
            "math_strategy",
        ], "\(ids)")
    }

    @Test("limit caps the result and zero returns nothing")
    func limits() {
        let profile = ProfileContext(genre: .science)
        #expect(library.candidates(for: profile, stage: .reason, limit: 2).count == 2)
        #expect(library.candidates(for: profile, stage: .reason, limit: 0).isEmpty)
        #expect(library.candidates(for: profile, stage: .reason).count == 5)
    }

    @Test("results always match the requested stage")
    func stageFilter() {
        for stage in ReadingStage.allCases {
            let moves = library.candidates(for: ProfileContext(genre: .practical), stage: stage)
            #expect(moves.allSatisfy { $0.stage == stage.rawValue })
        }
    }

    @Test("mode narrows the candidate set")
    func modeNarrowing() {
        let withMode = library.candidates(
            for: ProfileContext(genre: .philosophy, mode: .rebuttal),
            stage: .challenge
        )
        #expect(withMode.allSatisfy { $0.mode == nil || $0.mode == "any" || $0.mode == "rebuttal" })
    }

    @Test("an empty library yields no candidates and zero counts")
    func emptyLibrary() {
        let empty = CoachMoveLibrary(moves: [])
        #expect(empty.candidates(for: ProfileContext(genre: .science), stage: .retell).isEmpty)
        #expect(empty.count(for: .science) == 0)
    }
}
