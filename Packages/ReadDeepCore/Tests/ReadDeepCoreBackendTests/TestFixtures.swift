import Foundation

@testable import ReadDeepCore

enum Fixtures {
    static func context(
        genre: GenreProfile = .literature,
        subgenre: String? = nil,
        mode: ReadingMode? = nil,
        stage: ReadingStage = .retell,
        goal: String? = nil,
        turns: [TurnSnapshot] = [],
        cards: [CardSnapshot] = [],
        notes: [CoachNoteSnapshot] = []
    ) -> CoachContext {
        CoachContext(
            goal: goal,
            profile: ProfileContext(genre: genre, subgenre: subgenre, mode: mode),
            stage: stage,
            recentTurns: turns,
            authorizedCards: cards,
            coachNotes: notes
        )
    }

    static func move(
        _ id: String,
        genre: String = "any",
        subgenre: String? = "any",
        mode: String? = "any",
        stage: String = "any",
        move: String = "中性追问"
    ) -> CoachMove {
        CoachMove(
            id: id,
            genre: genre,
            subgenre: subgenre,
            mode: mode,
            stage: stage,
            move: move
        )
    }

    static func output(
        profile: GenreProfile = .literature,
        stage: ReadingStage = .retell,
        moveID: String = "uni_example",
        acknowledgment: String = "我听到你说的了。",
        question: String = "你能举一个具体的例子吗？",
        stop: Bool = false
    ) -> CoachOutput {
        CoachOutput(
            profile: profile,
            stage: stage,
            moveID: moveID,
            acknowledgment: acknowledgment,
            question: question,
            stop: stop
        )
    }

    static func userTurn(_ text: String) -> TurnSnapshot {
        TurnSnapshot(role: .user, content: text)
    }

    static func assistantTurn(_ text: String) -> TurnSnapshot {
        TurnSnapshot(role: .assistant, content: text)
    }
}
