import Foundation

/// In-memory coaching preferences (陪读偏好). Max five entries is a UI rule;
/// the demo repository just stores whatever the container sends.
actor DemoCoachNoteRepository: CoachNoteRepository {
    private var stored: [CoachNoteSnapshot] = []

    func notes() async throws -> [CoachNoteSnapshot] {
        stored
    }

    func save(_ note: CoachNoteSnapshot) async throws {
        if let index = stored.firstIndex(where: { $0.id == note.id }) {
            stored[index] = note
        } else {
            stored.append(note)
        }
    }

    func remove(id: UUID) async throws {
        stored.removeAll { $0.id == id }
    }

    func removeAll() {
        stored.removeAll()
    }
}
