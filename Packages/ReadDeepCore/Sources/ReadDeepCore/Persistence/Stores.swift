import Foundation

// =============================================================================
// Storage surface — implemented by the backend agent.
//
// v0.1 slice: the repository protocols are the contract; `ReadDeepStore` is the
// Core Data implementation and the `InMemory*` types are deterministic doubles
// used by previews, UI tests, and unit tests.
// =============================================================================

/// Core Data backed store. Uses a programmatic `NSManagedObjectModel`
/// (ReadDeepModel) so the model can be unit-tested without Xcode resources.
public actor ReadDeepStore: ShelfRepository, SessionRepository, CardRepository, CoachNoteRepository {
    public enum Mode: Sendable {
        case inMemory
        case onDisk(url: URL)
    }

    public init(mode: Mode = .inMemory) async throws {
        throw CoreError.notImplemented("ReadDeepStore.init") // STUB
    }

    // ShelfRepository
    public func entries() async throws -> [ShelfEntrySnapshot] { [] }
    public func add(_ book: BookSnapshot) async throws -> ShelfEntrySnapshot { throw CoreError.notImplemented("add") }
    public func setStatus(entryID: UUID, status: ShelfStatus) async throws {}
    public func remove(entryID: UUID) async throws {}

    // SessionRepository
    public func createSession(bookID: UUID, goal: String?, profile: ProfileContext) async throws -> SessionSnapshot {
        throw CoreError.notImplemented("createSession")
    }
    public func session(id: UUID) async throws -> SessionSnapshot? { nil }
    public func append(_ turn: TurnSnapshot, to sessionID: UUID) async throws {}
    public func turns(in sessionID: UUID) async throws -> [TurnSnapshot] { [] }
    public func advanceStage(_ stage: ReadingStage, for sessionID: UUID) async throws {}
    public func finish(sessionID: UUID) async throws {}

    // CardRepository
    public func cards(bookID: UUID?) async throws -> [CardSnapshot] { [] }
    public func drafts() async throws -> [CardSnapshot] { [] }
    public func saveDraft(_ card: CardSnapshot, sourceTurnIDs: [UUID]) async throws {}
    public func confirmDraft(cardID: UUID) async throws -> CardSnapshot { throw CoreError.notImplemented("confirmDraft") }
    public func editCard(cardID: UUID, with content: CardSnapshot, deviceID: String) async throws -> CardSnapshot {
        throw CoreError.notImplemented("editCard")
    }
    public func versions(of cardID: UUID) async throws -> [CardVersionSnapshot] { [] }
    public func review(cardID: UUID, versionID: UUID, stance: ReviewStance, note: String?) async throws {}
    public func deleteCard(cardID: UUID) async throws {}

    // CoachNoteRepository
    public func notes() async throws -> [CoachNoteSnapshot] { [] }
    public func save(_ note: CoachNoteSnapshot) async throws {}
    public func remove(id: UUID) async throws {}
}

// MARK: - In-memory doubles

public actor InMemoryShelfRepository: ShelfRepository {
    public init(books: [BookSnapshot] = []) {}

    public func entries() async throws -> [ShelfEntrySnapshot] { [] }
    public func add(_ book: BookSnapshot) async throws -> ShelfEntrySnapshot {
        throw CoreError.notImplemented("InMemoryShelfRepository.add")
    }
    public func setStatus(entryID: UUID, status: ShelfStatus) async throws {}
    public func remove(entryID: UUID) async throws {}
}

public actor InMemorySessionRepository: SessionRepository {
    public init() {}

    public func createSession(bookID: UUID, goal: String?, profile: ProfileContext) async throws -> SessionSnapshot {
        throw CoreError.notImplemented("InMemorySessionRepository.createSession")
    }
    public func session(id: UUID) async throws -> SessionSnapshot? { nil }
    public func append(_ turn: TurnSnapshot, to sessionID: UUID) async throws {}
    public func turns(in sessionID: UUID) async throws -> [TurnSnapshot] { [] }
    public func advanceStage(_ stage: ReadingStage, for sessionID: UUID) async throws {}
    public func finish(sessionID: UUID) async throws {}
}

public actor InMemoryCardRepository: CardRepository {
    public init() {}

    public func cards(bookID: UUID?) async throws -> [CardSnapshot] { [] }
    public func drafts() async throws -> [CardSnapshot] { [] }
    public func saveDraft(_ card: CardSnapshot, sourceTurnIDs: [UUID]) async throws {}
    public func confirmDraft(cardID: UUID) async throws -> CardSnapshot { throw CoreError.notImplemented("confirmDraft") }
    public func editCard(cardID: UUID, with content: CardSnapshot, deviceID: String) async throws -> CardSnapshot {
        throw CoreError.notImplemented("editCard")
    }
    public func versions(of cardID: UUID) async throws -> [CardVersionSnapshot] { [] }
    public func review(cardID: UUID, versionID: UUID, stance: ReviewStance, note: String?) async throws {}
    public func deleteCard(cardID: UUID) async throws {}
}

public actor InMemoryCoachNoteRepository: CoachNoteRepository {
    public init() {}

    public func notes() async throws -> [CoachNoteSnapshot] { [] }
    public func save(_ note: CoachNoteSnapshot) async throws {}
    public func remove(id: UUID) async throws {}
}

public actor InMemoryAnalytics: EventLogging {
    public init() {}

    public func log(_ name: AnalyticsEventName, props: [String: String]) async {}
    public func all() async -> [AnalyticsRecord] { [] }
}
