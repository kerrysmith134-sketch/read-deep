import Foundation

/// The closing comparison feedback: "which line helped?" / "which was the
/// most useless?" — offered over the last few assistant lines of a session.
public enum SessionComparison {
    public static func candidates(from turns: [TurnSnapshot], limit: Int = 5) -> [TurnSnapshot] {
        let usable = turns.filter { turn in
            turn.role == .assistant
                && turn.status == .complete
                && !turn.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return Array(usable.suffix(max(0, limit)))
    }

    public static func hasEnoughToCompare(_ turns: [TurnSnapshot]) -> Bool {
        candidates(from: turns).count >= 2
    }
}
