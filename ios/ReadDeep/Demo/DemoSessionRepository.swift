import Foundation

/// In-memory reading sessions for the demo, following the frozen
/// `SessionRepository` semantics (append order, turnCount, stage, finish).
actor DemoSessionRepository: SessionRepository {
    private var sessions: [UUID: SessionSnapshot] = [:]
    private var turnsBySession: [UUID: [TurnSnapshot]] = [:]

    func createSession(bookID: UUID, goal: String?, profile: ProfileContext) async throws -> SessionSnapshot {
        let snapshot = SessionSnapshot(
            bookID: bookID,
            goal: goal,
            profile: profile,
            stage: .retell,
            turnCount: 0,
            isFinished: false
        )
        sessions[snapshot.id] = snapshot
        turnsBySession[snapshot.id] = []
        return snapshot
    }

    func session(id: UUID) async throws -> SessionSnapshot? {
        sessions[id]
    }

    func append(_ turn: TurnSnapshot, to sessionID: UUID) async throws {
        guard var snapshot = sessions[sessionID] else { return }
        turnsBySession[sessionID, default: []].append(turn)
        snapshot.turnCount = turnsBySession[sessionID]?.count ?? 0
        if let stage = turn.stage, turn.role == .assistant {
            snapshot.stage = stage
        }
        sessions[sessionID] = snapshot
    }

    func turns(in sessionID: UUID) async throws -> [TurnSnapshot] {
        turnsBySession[sessionID] ?? []
    }

    func advanceStage(_ stage: ReadingStage, for sessionID: UUID) async throws {
        sessions[sessionID]?.stage = stage
    }

    func finish(sessionID: UUID) async throws {
        sessions[sessionID]?.isFinished = true
    }

    // MARK: Demo helpers

    func setGoal(_ goal: String?, for sessionID: UUID) async throws {
        let trimmed = goal?.trimmingCharacters(in: .whitespacesAndNewlines)
        sessions[sessionID]?.goal = (trimmed?.isEmpty ?? true) ? nil : trimmed
    }

    func allSessions() async throws -> [SessionSnapshot] {
        sessions.values.sorted { $0.createdAt > $1.createdAt }
    }

    func deleteSession(id: UUID) async throws {
        sessions.removeValue(forKey: id)
        turnsBySession.removeValue(forKey: id)
    }

    func eraseAllSessions() async throws {
        sessions.removeAll()
        turnsBySession.removeAll()
    }

    func pruneTurns(olderThan cutoff: Date) async throws -> Int {
        var removed = 0
        var keptBySession: [UUID: [TurnSnapshot]] = [:]
        for (sessionID, turns) in turnsBySession {
            let kept = turns.filter { $0.createdAt >= cutoff }
            removed += turns.count - kept.count
            keptBySession[sessionID] = kept
        }
        turnsBySession = keptBySession
        for (sessionID, kept) in keptBySession {
            if var session = sessions[sessionID] {
                session.turnCount = kept.count
                sessions[sessionID] = session
            }
        }
        return removed
    }

    func removeAll() {
        sessions.removeAll()
        turnsBySession.removeAll()
    }
}
