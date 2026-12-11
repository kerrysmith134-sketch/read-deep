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

    func eraseAllSessions() async throws {
        sessions.removeAll()
        turnsBySession.removeAll()
    }

    func removeAll() {
        sessions.removeAll()
        turnsBySession.removeAll()
    }
}
