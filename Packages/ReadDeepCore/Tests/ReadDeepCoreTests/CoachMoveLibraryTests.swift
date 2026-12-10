import Testing
@testable import ReadDeepCore

// =============================================================================
// SPEC §3.6 — CoachMoveLibrary
//
// Filter (all must hold):
//   stage == stage.rawValue
//   genre == "any" || genre == profile.genre.rawValue
//   profile.subgenre == nil || move.subgenre == nil || move.subgenre == "any"
//                              || move.subgenre == profile.subgenre
//   profile.mode == nil || move.mode == nil || move.mode == "any"
//                              || move.mode == profile.mode!.rawValue
// Sort by stage (enum order) then id; return the first `limit`.
// count(for:) = genre == "any" || genre == profile (6 x 15 + 20 any).
// =============================================================================

@Suite("CoachMoveLibrary")
struct CoachMoveLibraryTests {
    /// Independent re-implementation of SPEC §3.6, used as the oracle.
    private func specCandidates(
        _ moves: [CoachMove],
        profile: ProfileContext,
        stage: ReadingStage,
        limit: Int
    ) -> [CoachMove] {
        let filtered = moves.filter { move in
            guard move.stage == stage.rawValue else { return false }
            guard move.genre == "any" || move.genre == profile.genre.rawValue else { return false }
            if let subgenre = profile.subgenre {
                if let moveSubgenre = move.subgenre,
                   moveSubgenre != "any",
                   moveSubgenre != subgenre {
                    return false
                }
            }
            if let mode = profile.mode {
                if let moveMode = move.mode,
                   moveMode != "any",
                   moveMode != mode.rawValue {
                    return false
                }
            }
            return true
        }
        // Every surviving move has the same stage, so the SPEC's "stage, then id"
        // ordering reduces to ascending id.
        let sorted = filtered.sorted { $0.id < $1.id }
        return Array(sorted.prefix(max(0, limit)))
    }

    private var profiles: [ProfileContext] {
        GenreProfile.allCases.map { ProfileContext(genre: $0) }
    }

    // MARK: - Built-in bank

    @Test("the built-in bank contains 110 moves")
    func builtInCount() {
        #expect(CoachMoveLibrary.builtIn().moves.count == 110)
    }

    @Test("move ids are unique")
    func uniqueIDs() {
        let ids = CoachMoveLibrary.builtIn().moves.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test("every genre contributes 15 moves plus the 20 universal ones")
    func countPerGenre() {
        let library = CoachMoveLibrary.builtIn()
        for genre in GenreProfile.allCases {
            #expect(library.count(for: genre) == 35, "genre \(genre.rawValue)")
        }
    }

    @Test("candidates agree with the independent SPEC oracle for every profile and stage")
    func candidatesMatchOracle() {
        let library = CoachMoveLibrary.builtIn()
        for profile in profiles {
            for stage in ReadingStage.allCases {
                let actual = library.candidates(for: profile, stage: stage).map(\.id)
                let expected = specCandidates(library.moves, profile: profile, stage: stage, limit: 5).map(\.id)
                #expect(actual == expected, "\(profile.genre.rawValue)/\(stage.rawValue)")
            }
        }
    }

    @Test("every candidate matches the stage filter")
    func candidatesStageFilter() {
        let library = CoachMoveLibrary.builtIn()
        for profile in profiles {
            for stage in ReadingStage.allCases {
                for move in library.candidates(for: profile, stage: stage) {
                    #expect(move.stage == stage.rawValue, "\(profile.genre.rawValue)/\(stage.rawValue): \(move.id)")
                }
            }
        }
    }

    @Test("candidates are genre-compatible with the profile")
    func candidatesGenreFilter() {
        let library = CoachMoveLibrary.builtIn()
        for profile in profiles {
            for stage in ReadingStage.allCases {
                for move in library.candidates(for: profile, stage: stage) {
                    #expect(
                        move.genre == "any" || move.genre == profile.genre.rawValue,
                        "\(move.id) genre \(move.genre) for \(profile.genre.rawValue)"
                    )
                }
            }
        }
    }

    @Test("candidates respect subgenre and mode when the profile sets them")
    func candidatesTagFilters() {
        let library = CoachMoveLibrary.builtIn()
        let constrained = [
            ProfileContext(genre: .literature, subgenre: "fiction", mode: .character),
            ProfileContext(genre: .literature, subgenre: "poetry", mode: .closeReading),
            ProfileContext(genre: .practical, mode: .action),
            ProfileContext(genre: .science, mode: .method),
        ]
        for profile in constrained {
            for stage in ReadingStage.allCases {
                for move in library.candidates(for: profile, stage: stage) {
                    if let subgenre = profile.subgenre {
                        #expect(
                            move.subgenre == nil || move.subgenre == "any" || move.subgenre == subgenre,
                            "\(move.id) subgenre \(move.subgenre ?? "nil") for \(subgenre)"
                        )
                    }
                    if let mode = profile.mode {
                        #expect(
                            move.mode == nil || move.mode == "any" || move.mode == mode.rawValue,
                            "\(move.id) mode \(move.mode ?? "nil") for \(mode.rawValue)"
                        )
                    }
                }
            }
        }
    }

    @Test("bank-only stages (any / orient) never become candidates")
    func bankOnlyStagesNeverCandidate() {
        let library = CoachMoveLibrary.builtIn()
        for profile in profiles {
            for stage in ReadingStage.allCases {
                for move in library.candidates(for: profile, stage: stage) {
                    #expect(move.stage != "any" && move.stage != "orient", "unexpected candidate \(move.id)")
                }
            }
        }
    }

    @Test("candidate ids are sorted lexicographically within a stage")
    func candidatesSortedByID() {
        let library = CoachMoveLibrary.builtIn()
        for profile in profiles {
            for stage in ReadingStage.allCases {
                let ids = library.candidates(for: profile, stage: stage).map(\.id)
                #expect(ids == ids.sorted(), "\(profile.genre.rawValue)/\(stage.rawValue)")
            }
        }
    }

    @Test("candidates are capped at five by default")
    func candidatesCappedAtFive() {
        let library = CoachMoveLibrary.builtIn()
        for profile in profiles {
            for stage in ReadingStage.allCases {
                #expect(library.candidates(for: profile, stage: stage).count <= 5)
            }
        }
    }

    @Test("the limit parameter is honoured")
    func candidatesLimit() {
        let library = CoachMoveLibrary.builtIn()
        let profile = ProfileContext(genre: .philosophy)
        for stage in ReadingStage.allCases {
            let full = specCandidates(library.moves, profile: profile, stage: stage, limit: 100)
            for limit in [0, 1, 2, 3, 5, 10] {
                let expected = Array(full.prefix(limit)).map(\.id)
                let actual = library.candidates(for: profile, stage: stage, limit: limit).map(\.id)
                #expect(actual == expected, "\(stage.rawValue) limit \(limit)")
            }
        }
    }

    // MARK: - Custom bank (filters in isolation from the shipped data)

    private var customMoves: [CoachMove] {
        [
            makeMove(id: "a", genre: "literature", stage: "retell"),
            makeMove(id: "b", genre: "any", stage: "retell"),
            makeMove(id: "c", genre: "philosophy", stage: "retell"),
            makeMove(id: "d", genre: "literature", subgenre: "poetry", stage: "retell"),
            makeMove(id: "e", genre: "literature", subgenre: "fiction", mode: "craft", stage: "retell"),
            makeMove(id: "f", genre: "literature", subgenre: "fiction", mode: "any", stage: "retell"),
            makeMove(id: "g", genre: "any", stage: "clarify"),
            makeMove(id: "h", genre: "any", stage: "any"),
            makeMove(id: "i", genre: "any", stage: "orient"),
        ]
    }

    @Test("an unconstrained literature profile sees genre-any and literature moves only")
    func customUnconstrained() {
        let library = CoachMoveLibrary(moves: customMoves)
        let ids = library.candidates(for: ProfileContext(genre: .literature), stage: .retell).map(\.id)
        #expect(ids == ["a", "b", "d", "e", "f"])
    }

    @Test("subgenre and mode narrow the custom candidate set")
    func customConstrained() {
        let library = CoachMoveLibrary(moves: customMoves)
        let profile = ProfileContext(genre: .literature, subgenre: "fiction", mode: .character)
        let ids = library.candidates(for: profile, stage: .retell).map(\.id)
        #expect(ids == ["a", "b", "f"])
    }

    @Test("the custom limit slices the sorted result")
    func customLimit() {
        let library = CoachMoveLibrary(moves: customMoves)
        let profile = ProfileContext(genre: .literature, subgenre: "fiction", mode: .character)
        #expect(library.candidates(for: profile, stage: .retell, limit: 2).map(\.id) == ["a", "b"])
        #expect(library.candidates(for: profile, stage: .retell, limit: 1).map(\.id) == ["a"])
        #expect(library.candidates(for: profile, stage: .retell, limit: 0).isEmpty)
    }

    @Test("bank-only stage values are filtered out of the custom bank")
    func customBankOnlyStages() {
        let library = CoachMoveLibrary(moves: customMoves)
        for stage in ReadingStage.allCases {
            let ids = library.candidates(for: ProfileContext(genre: .literature), stage: stage).map(\.id)
            #expect(!ids.contains("h"))
            #expect(!ids.contains("i"))
        }
    }

    @Test("count(for:) counts the profile plus the genre-any moves")
    func customCount() {
        let library = CoachMoveLibrary(moves: customMoves)
        #expect(library.count(for: .literature) == 8) // a, d, e, f + b, g, h, i
        #expect(library.count(for: .philosophy) == 5) // c + b, g, h, i
        #expect(library.count(for: .science) == 4) // b, g, h, i
    }

    @Test("an empty library yields no candidates and zero counts")
    func emptyLibrary() {
        let library = CoachMoveLibrary(moves: [])
        #expect(library.candidates(for: ProfileContext(genre: .literature), stage: .retell).isEmpty)
        for genre in GenreProfile.allCases {
            #expect(library.count(for: genre) == 0)
        }
    }

    @Test("candidates keep the move payload intact")
    func candidatesKeepPayload() {
        let library = CoachMoveLibrary(moves: customMoves)
        let candidates = library.candidates(for: ProfileContext(genre: .literature), stage: .retell)
        #expect(candidates.first?.move == "招式")
        #expect(candidates.first?.stage == "retell")
    }
}
