import CoreData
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
public actor ReadDeepStore: ShelfRepository, SessionRepository, CardRepository, CoachNoteRepository, EventLogging, SafetyEventLogging, FeedbackLogging, ReaderCaseLogging {
    public enum Mode: Sendable {
        case inMemory
        case onDisk(url: URL)
        /// CloudKit private database. Requires the iCloud entitlement and the
        /// container to exist; throws `CoreError.cloudKitUnavailable` instead of
        /// touching CloudKit when the build cannot use it.
        case cloudKit(containerIdentifier: String, url: URL)
    }

    private let managedContext: NSManagedObjectContext
    private let coordinator: NSPersistentStoreCoordinator

    public init(mode: Mode = .inMemory) async throws {
        if case let .cloudKit(containerIdentifier, url) = mode {
            try Self.requireCloudKitEntitlement(containerIdentifier)
            let container = NSPersistentCloudKitContainer(
                name: "ReadDeep",
                managedObjectModel: ReadDeepModel.make()
            )
            let description = NSPersistentStoreDescription(url: url)
            description.type = NSSQLiteStoreType
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.setOption(
                true as NSNumber,
                forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey
            )
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: containerIdentifier
            )
            container.persistentStoreDescriptions = [description]

            try await Self.loadCloudKitContainer(container)

            let context = container.newBackgroundContext()
            context.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
            self.coordinator = container.persistentStoreCoordinator
            self.managedContext = context
            return
        }

        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: ReadDeepModel.make())
        let storeType: String
        let storeURL: URL?
        switch mode {
        case .inMemory:
            storeType = NSInMemoryStoreType
            storeURL = nil
        case .onDisk(let url):
            storeType = NSSQLiteStoreType
            storeURL = url
        case .cloudKit:
            // Handled by the early return above.
            throw CoreError.cloudKitUnavailable("CloudKit mode was not provisioned")
        }
        try coordinator.addPersistentStore(
            ofType: storeType,
            configurationName: nil,
            at: storeURL,
            options: [
                NSMigratePersistentStoresAutomaticallyOption: true,
                NSInferMappingModelAutomaticallyOption: true,
            ]
        )

        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        self.coordinator = coordinator
        self.managedContext = context
    }

    // MARK: CloudKit provisioning

    private static func requireCloudKitEntitlement(_ containerIdentifier: String) throws {
        guard !containerIdentifier.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw CoreError.cloudKitUnavailable("empty CloudKit container identifier")
        }
        #if os(macOS)
        guard CloudKitEntitlements.isEntitled(for: containerIdentifier) else {
            throw CoreError.cloudKitUnavailable(
                "missing iCloud entitlement for \(containerIdentifier)"
            )
        }
        #else
        // iOS cannot read its own entitlements; the build flag ships together
        // with them, so it is the closest available guard. A load error below
        // is still surfaced as cloudKitUnavailable instead of a crash.
        guard Bundle.main.object(forInfoDictionaryKey: "ReadDeepCloudKitEnabled") as? Bool == true else {
            throw CoreError.cloudKitUnavailable("ReadDeepCloudKitEnabled is off")
        }
        #endif
    }

    private static func loadCloudKitContainer(
        _ container: NSPersistentCloudKitContainer
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            container.loadPersistentStores { _, error in
                if let error {
                    continuation.resume(
                        throwing: CoreError.cloudKitUnavailable(error.localizedDescription)
                    )
                } else {
                    continuation.resume()
                }
            }
        }
    }

    // MARK: ShelfRepository

    public func entries() async throws -> [ShelfEntrySnapshot] {
        try withContext { context in
            let entries: [ReadDeepShelfEntry] = try fetch(
                ReadDeepShelfEntry.self,
                entity: "ShelfEntry",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: true)]
            )
            return entries.compactMap(\.snapshot)
        }
    }

    public func add(_ book: BookSnapshot) async throws -> ShelfEntrySnapshot {
        try withContext { context in
            let existing: [ReadDeepShelfEntry] = try fetch(
                ReadDeepShelfEntry.self,
                entity: "ShelfEntry",
                context: context,
                predicate: NSPredicate(format: "book.id == %@", book.id.uuidString)
            )
            if let entry = existing.first, let snapshot = entry.snapshot {
                return snapshot
            }

            let bookEntity = try upsertBook(book, context: context)
            let entry = try insert(ReadDeepShelfEntry.self, entity: "ShelfEntry", context: context)
            entry.id = UUID().uuidString
            entry.status = ShelfStatus.wantToRead.rawValue
            entry.progressChapter = 0
            entry.createdAt = Date()
            entry.book = bookEntity
            try save(context)
            guard let snapshot = entry.snapshot else {
                throw CoreError.invalidContext("shelf entry lost its book")
            }
            return snapshot
        }
    }

    public func setStatus(entryID: UUID, status: ShelfStatus) async throws {
        try withContext { context in
            let matches: [ReadDeepShelfEntry] = try fetch(
                ReadDeepShelfEntry.self,
                entity: "ShelfEntry",
                context: context,
                predicate: NSPredicate(format: "id == %@", entryID.uuidString)
            )
            guard let entry = matches.first else {
                throw ShelfError.entryNotFound(entryID)
            }
            if status == .reading, entry.status != ShelfStatus.reading.rawValue {
                let limit = SessionLimits.default.maxActiveBooks
                let active: [ReadDeepShelfEntry] = try fetch(
                    ReadDeepShelfEntry.self,
                    entity: "ShelfEntry",
                    context: context,
                    predicate: NSPredicate(format: "status == %@", ShelfStatus.reading.rawValue)
                )
                guard active.count < limit else {
                    throw ShelfError.activeReadingLimitReached(limit: limit)
                }
            }
            entry.status = status.rawValue
            try save(context)
        }
    }

    public func setProgress(entryID: UUID, chapter: Int) async throws {
        try withContext { context in
            let matches: [ReadDeepShelfEntry] = try fetch(
                ReadDeepShelfEntry.self,
                entity: "ShelfEntry",
                context: context,
                predicate: NSPredicate(format: "id == %@", entryID.uuidString)
            )
            guard let entry = matches.first else {
                throw ShelfError.entryNotFound(entryID)
            }
            entry.progressChapter = Int32(max(0, chapter))
            try save(context)
        }
    }

    public func remove(entryID: UUID) async throws {
        try withContext { context -> Void in
            let matches: [ReadDeepShelfEntry] = try fetch(
                ReadDeepShelfEntry.self,
                entity: "ShelfEntry",
                context: context,
                predicate: NSPredicate(format: "id == %@", entryID.uuidString)
            )
            guard let entry = matches.first else { return }
            context.delete(entry)
            try save(context)
        }
    }

    public func chapterTitles(for bookID: UUID) async throws -> [String]? {
        try withContext { context -> [String]? in
            guard let book = try findBook(id: bookID, context: context) else { return nil }
            guard let json = book.chaptersJSON,
                  let data = json.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode([String].self, from: data)
        }
    }

    public func setChapterTitles(_ titles: [String], for bookID: UUID) async throws {
        try withContext { context -> Void in
            guard let book = try findBook(id: bookID, context: context) else { return }
            let data = try JSONEncoder().encode(titles)
            book.chaptersJSON = String(data: data, encoding: .utf8)
            try save(context)
        }
    }

    public func eraseAllBooks() async throws {
        try withContext { context -> Void in
            let books: [ReadDeepBook] = try fetch(
                ReadDeepBook.self,
                entity: "Book",
                context: context
            )
            for book in books { context.delete(book) }
            try save(context)
        }
    }

    // MARK: SessionRepository

    public func createSession(bookID: UUID, goal: String?, profile: ProfileContext) async throws -> SessionSnapshot {
        try withContext { context in
            let book: ReadDeepBook
            if let existing = try findBook(id: bookID, context: context) {
                book = existing
            } else {
                book = try makePlaceholderBook(id: bookID, context: context)
            }
            let session = try insert(ReadDeepSession.self, entity: "ReadingSession", context: context)
            session.id = UUID().uuidString
            session.bookID = bookID.uuidString
            session.goal = goal
            session.profileJSON = ReadDeepSession.encodeProfile(profile)
            session.stage = ReadingStage.retell.rawValue
            session.turnCount = 0
            session.isFinished = false
            session.createdAt = Date()
            session.book = book
            try save(context)
            return session.snapshot
        }
    }

    public func session(id: UUID) async throws -> SessionSnapshot? {
        try withContext { context in
            let matches: [ReadDeepSession] = try fetch(
                ReadDeepSession.self,
                entity: "ReadingSession",
                context: context,
                predicate: NSPredicate(format: "id == %@", id.uuidString)
            )
            return matches.first?.snapshot
        }
    }

    public func append(_ turn: TurnSnapshot, to sessionID: UUID) async throws {
        try withContext { context -> Void in
            let matches: [ReadDeepSession] = try fetch(
                ReadDeepSession.self,
                entity: "ReadingSession",
                context: context,
                predicate: NSPredicate(format: "id == %@", sessionID.uuidString)
            )
            guard let session = matches.first else { return }
            let existing: [ReadDeepTurn] = try fetch(
                ReadDeepTurn.self,
                entity: "Turn",
                context: context,
                predicate: NSPredicate(format: "session.id == %@", sessionID.uuidString)
            )
            let entity = try insert(ReadDeepTurn.self, entity: "Turn", context: context)
            entity.id = turn.id.uuidString
            entity.role = turn.role.rawValue
            entity.content = turn.content
            entity.status = turn.status.rawValue
            entity.stage = turn.stage?.rawValue
            entity.createdAt = turn.createdAt
            entity.sortIndex = Int32(existing.count)
            entity.session = session
            session.turnCount = Int32(existing.count + 1)
            try save(context)
        }
    }

    public func turns(in sessionID: UUID) async throws -> [TurnSnapshot] {
        try withContext { context in
            let turns: [ReadDeepTurn] = try fetch(
                ReadDeepTurn.self,
                entity: "Turn",
                context: context,
                predicate: NSPredicate(format: "session.id == %@", sessionID.uuidString),
                sort: [NSSortDescriptor(key: "sortIndex", ascending: true)]
            )
            return turns.map(\.snapshot)
        }
    }

    public func advanceStage(_ stage: ReadingStage, for sessionID: UUID) async throws {
        try withContext { context -> Void in
            guard let session = try findSession(id: sessionID, context: context) else { return }
            session.stage = stage.rawValue
            try save(context)
        }
    }

    public func finish(sessionID: UUID) async throws {
        try withContext { context -> Void in
            guard let session = try findSession(id: sessionID, context: context) else { return }
            session.isFinished = true
            try save(context)
        }
    }

    public func setGoal(_ goal: String?, for sessionID: UUID) async throws {
        try withContext { context in
            guard let session = try findSession(id: sessionID, context: context) else { return }
            let trimmed = goal?.trimmingCharacters(in: .whitespacesAndNewlines)
            session.goal = (trimmed?.isEmpty ?? true) ? nil : trimmed
            try save(context)
        }
    }

    public func allSessions() async throws -> [SessionSnapshot] {
        try withContext { context in
            let sessions: [ReadDeepSession] = try fetch(
                ReadDeepSession.self,
                entity: "ReadingSession",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: false)]
            )
            return sessions.map(\.snapshot)
        }
    }

    public func deleteSession(id: UUID) async throws {
        try withContext { context -> Void in
            guard let session = try findSession(id: id, context: context) else { return }
            // The turns relationship is cascade-delete, so its transcript goes too.
            context.delete(session)
            try save(context)
        }
    }

    public func eraseAllSessions() async throws {
        try withContext { context in
            let sessions: [ReadDeepSession] = try fetch(
                ReadDeepSession.self,
                entity: "ReadingSession",
                context: context
            )
            for session in sessions {
                // The turns relationship is cascade-delete, so turns go with it.
                context.delete(session)
            }
            try save(context)
        }
    }

    public func pruneTurns(olderThan cutoff: Date) async throws -> Int {
        try withContext { context -> Int in
            let expired: [ReadDeepTurn] = try fetch(
                ReadDeepTurn.self,
                entity: "Turn",
                context: context,
                predicate: NSPredicate(format: "createdAt < %@", cutoff as NSDate)
            )
            for turn in expired {
                context.delete(turn)
            }
            try save(context)
            return expired.count
        }
    }

    // MARK: CardRepository

    /// `nil` returns every confirmed, undeleted card; a book id narrows the same
    /// fetch to that book. Ordering stays newest-first in both cases. Rows that
    /// predate the book association carry no `bookID` and are therefore only
    /// reachable through `nil`.
    public func cards(bookID: UUID?) async throws -> [CardSnapshot] {
        try withContext { context in
            var format = "status == %@ AND deletedAt == nil"
            var arguments: [Any] = [Self.confirmedStatus]
            if let bookID {
                format += " AND bookID == %@"
                arguments.append(bookID.uuidString)
            }
            let cards: [ReadDeepThoughtCard] = try fetch(
                ReadDeepThoughtCard.self,
                entity: "ThoughtCard",
                context: context,
                predicate: NSPredicate(format: format, argumentArray: arguments),
                sort: [NSSortDescriptor(key: "createdAt", ascending: false)]
            )
            return cards.map(\.snapshot)
        }
    }

    public func drafts() async throws -> [CardSnapshot] {
        try withContext { context in
            let cards: [ReadDeepThoughtCard] = try fetch(
                ReadDeepThoughtCard.self,
                entity: "ThoughtCard",
                context: context,
                predicate: NSPredicate(format: "status == %@ AND deletedAt == nil", Self.draftStatus),
                sort: [NSSortDescriptor(key: "createdAt", ascending: false)]
            )
            return cards.map(\.snapshot)
        }
    }

    public func saveDraft(_ card: CardSnapshot, sourceTurnIDs: [UUID]) async throws {
        try withContext { context -> Void in
            let sourceJSON = Self.encodeTurnIDs(sourceTurnIDs)
            if let existing = try findCard(id: card.id, context: context) {
                existing.apply(card)
                existing.status = Self.draftStatus
                existing.sourceTurnIDsJSON = sourceJSON
            } else {
                let entity = try insert(ReadDeepThoughtCard.self, entity: "ThoughtCard", context: context)
                entity.id = card.id.uuidString
                entity.createdAt = Date()
                entity.apply(card)
                entity.status = Self.draftStatus
                entity.sourceTurnIDsJSON = sourceJSON
            }
            try save(context)
        }
    }

    public func confirmDraft(cardID: UUID) async throws -> CardSnapshot {
        try withContext { context in
            guard let card = try findCard(id: cardID, context: context), card.deletedAt == nil else {
                throw CoreError.invalidContext("draft not found: \(cardID)")
            }
            card.status = Self.confirmedStatus
            card.confirmedAt = card.confirmedAt ?? Date()
            card.version = 1
            let versions = try existingVersions(of: cardID, context: context)
            if versions.isEmpty {
                let version = try insert(ReadDeepCardVersion.self, entity: "CardVersion", context: context)
                version.id = UUID().uuidString
                version.cardID = cardID.uuidString
                version.parentVersionID = nil
                version.contentHash = CardDraftValidator().contentHash(of: card.snapshot)
                version.deviceID = Self.localDeviceID
                version.snapshotJSON = ReadDeepCardVersion.encodeSnapshot(card.snapshot)
                version.sortIndex = 0
                version.createdAt = Date()
                version.card = card
            }
            try save(context)
            return card.snapshot
        }
    }

    public func editCard(cardID: UUID, with content: CardSnapshot, deviceID: String) async throws -> CardSnapshot {
        try withContext { context in
            guard let card = try findCard(id: cardID, context: context),
                  card.deletedAt == nil,
                  card.status == Self.confirmedStatus
            else {
                throw CoreError.invalidContext("confirmed card not found: \(cardID)")
            }
            let versions = try existingVersions(of: cardID, context: context)
            let parent = versions.last
            let nextVersion = (parent?.snapshot.snapshot.version ?? Int(card.version)) + 1

            let existingBookID = card.bookID.flatMap(UUID.init(uuidString:))
            if let requestedBook = content.bookID, requestedBook != existingBookID {
                throw CoreError.invalidContext("a card cannot move to another book")
            }
            var updated = content
            updated.id = cardID
            updated.version = nextVersion
            if updated.bookID == nil {
                updated.bookID = existingBookID
            }
            card.apply(updated)

            let entity = try insert(ReadDeepCardVersion.self, entity: "CardVersion", context: context)
            entity.id = UUID().uuidString
            entity.cardID = cardID.uuidString
            entity.parentVersionID = parent?.id
            entity.contentHash = CardDraftValidator().contentHash(of: updated)
            entity.deviceID = deviceID
            entity.snapshotJSON = ReadDeepCardVersion.encodeSnapshot(updated)
            entity.sortIndex = Int32(versions.count)
            entity.createdAt = Date()
            entity.card = card
            try save(context)
            return updated
        }
    }

    public func versions(of cardID: UUID) async throws -> [CardVersionSnapshot] {
        try withContext { context in
            try existingVersions(of: cardID, context: context).map(\.snapshot)
        }
    }

    public func review(cardID: UUID, versionID: UUID, stance: ReviewStance, note: String?) async throws {
        try withContext { context -> Void in
            let event = try insert(ReadDeepReviewEvent.self, entity: "ReviewEvent", context: context)
            event.id = UUID().uuidString
            event.cardID = cardID.uuidString
            event.versionID = versionID.uuidString
            event.stance = stance.rawValue
            event.note = note
            event.createdAt = Date()
            try save(context)
        }
    }

    public func reviews(of cardID: UUID) async throws -> [CardReviewRecord] {
        try withContext { context in
            let events: [ReadDeepReviewEvent] = try fetch(
                ReadDeepReviewEvent.self,
                entity: "ReviewEvent",
                context: context,
                predicate: NSPredicate(format: "cardID == %@", cardID.uuidString),
                sort: [NSSortDescriptor(key: "createdAt", ascending: false)]
            )
            return events.compactMap { event in
                guard
                    let id = UUID(uuidString: event.id),
                    let version = UUID(uuidString: event.versionID),
                    let stance = ReviewStance(rawValue: event.stance)
                else { return nil }
                return CardReviewRecord(
                    id: id,
                    cardID: cardID,
                    versionID: version,
                    stance: stance,
                    note: event.note,
                    createdAt: event.createdAt
                )
            }
        }
    }

    public func deleteCard(cardID: UUID) async throws {
        try withContext { context -> Void in
            guard let card = try findCard(id: cardID, context: context) else { return }
            card.deletedAt = Date()
            try save(context)
        }
    }

    public func deletedCards() async throws -> [DeletedCardRecord] {
        try withContext { context in
            let cards: [ReadDeepThoughtCard] = try fetch(
                ReadDeepThoughtCard.self,
                entity: "ThoughtCard",
                context: context,
                predicate: NSPredicate(format: "deletedAt != nil"),
                sort: [NSSortDescriptor(key: "deletedAt", ascending: false)]
            )
            return cards.compactMap { card in
                guard let deletedAt = card.deletedAt else { return nil }
                return DeletedCardRecord(card: card.snapshot, deletedAt: deletedAt)
            }
        }
    }

    public func restoreCard(cardID: UUID) async throws {
        try withContext { context -> Void in
            guard let card = try findCard(id: cardID, context: context) else { return }
            card.deletedAt = nil
            try save(context)
        }
    }

    public func purgeDeletedCards(olderThan cutoff: Date) async throws -> Int {
        try withContext { context in
            let expired: [ReadDeepThoughtCard] = try fetch(
                ReadDeepThoughtCard.self,
                entity: "ThoughtCard",
                context: context,
                predicate: NSPredicate(format: "deletedAt != nil AND deletedAt < %@", cutoff as NSDate)
            )
            for card in expired {
                let cardReviews: [ReadDeepReviewEvent] = try fetch(
                    ReadDeepReviewEvent.self,
                    entity: "ReviewEvent",
                    context: context,
                    predicate: NSPredicate(format: "cardID == %@", card.id)
                )
                for review in cardReviews { context.delete(review) }
                context.delete(card)
            }
            try save(context)
            return expired.count
        }
    }

    public func eraseAllCards() async throws {
        try withContext { context in
            let cards: [ReadDeepThoughtCard] = try fetch(
                ReadDeepThoughtCard.self,
                entity: "ThoughtCard",
                context: context
            )
            for card in cards { context.delete(card) }
            let reviews: [ReadDeepReviewEvent] = try fetch(
                ReadDeepReviewEvent.self,
                entity: "ReviewEvent",
                context: context
            )
            for review in reviews { context.delete(review) }
            try save(context)
        }
    }

    // MARK: CoachNoteRepository

    public func notes() async throws -> [CoachNoteSnapshot] {
        try withContext { context in
            let notes: [ReadDeepCoachNote] = try fetch(
                ReadDeepCoachNote.self,
                entity: "CoachNote",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: true)]
            )
            return notes.map(\.snapshot)
        }
    }

    public func save(_ note: CoachNoteSnapshot) async throws {
        try withContext { context -> Void in
            let matches: [ReadDeepCoachNote] = try fetch(
                ReadDeepCoachNote.self,
                entity: "CoachNote",
                context: context,
                predicate: NSPredicate(format: "id == %@", note.id.uuidString)
            )
            let entity: ReadDeepCoachNote
            if let existing = matches.first {
                entity = existing
            } else {
                let created = try insert(ReadDeepCoachNote.self, entity: "CoachNote", context: context)
                created.id = note.id.uuidString
                created.createdAt = Date()
                entity = created
            }
            entity.text = note.text
            entity.enabled = note.enabled
            try save(context)
        }
    }

    public func remove(id: UUID) async throws {
        try withContext { context -> Void in
            let matches: [ReadDeepCoachNote] = try fetch(
                ReadDeepCoachNote.self,
                entity: "CoachNote",
                context: context,
                predicate: NSPredicate(format: "id == %@", id.uuidString)
            )
            guard let note = matches.first else { return }
            context.delete(note)
            try save(context)
        }
    }

    // MARK: Core Data plumbing

    private static let confirmedStatus = "confirmed"
    private static let draftStatus = "draft"
    private static let localDeviceID = "local"

    private func withContext<T>(_ work: (NSManagedObjectContext) throws -> T) throws -> T {
        var outcome: Result<T, Error>?
        managedContext.performAndWait {
            outcome = Result { try work(managedContext) }
        }
        guard let outcome else {
            throw CoreError.invalidContext("core data context did not run")
        }
        return try outcome.get()
    }

    private func fetch<T: NSManagedObject>(
        _ type: T.Type,
        entity: String,
        context: NSManagedObjectContext,
        predicate: NSPredicate? = nil,
        sort: [NSSortDescriptor] = []
    ) throws -> [T] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = predicate
        request.sortDescriptors = sort
        return try context.fetch(request).compactMap { $0 as? T }
    }

    private func insert<T: NSManagedObject>(
        _ type: T.Type,
        entity: String,
        context: NSManagedObjectContext
    ) throws -> T {
        guard let object = NSEntityDescription.insertNewObject(forEntityName: entity, into: context) as? T else {
            throw CoreError.invalidContext("cannot insert \(entity)")
        }
        return object
    }

    private func save(_ context: NSManagedObjectContext) throws {
        guard context.hasChanges else { return }
        try context.save()
    }

    private func findBook(id: UUID, context: NSManagedObjectContext) throws -> ReadDeepBook? {
        try fetch(
            ReadDeepBook.self,
            entity: "Book",
            context: context,
            predicate: NSPredicate(format: "id == %@", id.uuidString)
        ).first
    }

    private func findSession(id: UUID, context: NSManagedObjectContext) throws -> ReadDeepSession? {
        try fetch(
            ReadDeepSession.self,
            entity: "ReadingSession",
            context: context,
            predicate: NSPredicate(format: "id == %@", id.uuidString)
        ).first
    }

    private func findCard(id: UUID, context: NSManagedObjectContext) throws -> ReadDeepThoughtCard? {
        try fetch(
            ReadDeepThoughtCard.self,
            entity: "ThoughtCard",
            context: context,
            predicate: NSPredicate(format: "id == %@", id.uuidString)
        ).first
    }

    private func existingVersions(
        of cardID: UUID,
        context: NSManagedObjectContext
    ) throws -> [ReadDeepCardVersion] {
        try fetch(
            ReadDeepCardVersion.self,
            entity: "CardVersion",
            context: context,
            predicate: NSPredicate(format: "cardID == %@", cardID.uuidString),
            sort: [NSSortDescriptor(key: "sortIndex", ascending: true)]
        )
    }

    private func upsertBook(_ snapshot: BookSnapshot, context: NSManagedObjectContext) throws -> ReadDeepBook {
        let book: ReadDeepBook
        if let existing = try findBook(id: snapshot.id, context: context) {
            book = existing
        } else {
            let created = try insert(ReadDeepBook.self, entity: "Book", context: context)
            created.id = snapshot.id.uuidString
            created.createdAt = Date()
            book = created
        }
        book.title = snapshot.title
        book.author = snapshot.author
        book.genre = snapshot.genre.rawValue
        book.subgenre = snapshot.subgenre
        book.isbn = snapshot.isbn
        book.workKey = snapshot.workKey
        book.pinyin = snapshot.pinyin
        book.pinyinInitials = snapshot.pinyinInitials
        book.hotScore = snapshot.hotScore
        return book
    }

    private func makePlaceholderBook(id: UUID, context: NSManagedObjectContext) throws -> ReadDeepBook {
        let book = try insert(ReadDeepBook.self, entity: "Book", context: context)
        book.id = id.uuidString
        book.title = ""
        book.author = ""
        book.genre = GenreProfile.practical.rawValue
        book.hotScore = 0
        book.createdAt = Date()
        return book
    }

    private static func encodeTurnIDs(_ ids: [UUID]) -> String {
        guard let data = try? JSONEncoder().encode(ids.map(\.uuidString)),
              let json = String(data: data, encoding: .utf8)
        else {
            return "[]"
        }
        return json
    }
    // MARK: FeedbackLogging

    public func logFeedback(_ record: FeedbackRecord) async {
        let tagsJSON = (try? JSONEncoder().encode(record.reasonTags))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        try? withContext { context -> Void in
            let event = try insert(ReadDeepFeedbackEvent.self, entity: "FeedbackEvent", context: context)
            event.id = record.id.uuidString
            event.sessionID = record.sessionID?.uuidString
            event.turnID = record.turnID?.uuidString
            event.signal = record.signal.rawValue
            event.reasonTagsJSON = tagsJSON
            event.note = record.note
            event.model = record.model
            event.coachVersion = record.coachVersion
            event.moveID = record.moveID
            event.createdAt = record.createdAt
            try save(context)
        }
    }

    public func feedbackEvents() async -> [FeedbackRecord] {
        (try? withContext { context -> [FeedbackRecord] in
            let events: [ReadDeepFeedbackEvent] = try fetch(
                ReadDeepFeedbackEvent.self,
                entity: "FeedbackEvent",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: false)]
            )
            return events.compactMap { event in
                guard
                    let id = UUID(uuidString: event.id),
                    let signal = FeedbackSignal(rawValue: event.signal)
                else { return nil }
                let tags = (event.reasonTagsJSON.data(using: .utf8))
                    .flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
                return FeedbackRecord(
                    id: id,
                    sessionID: event.sessionID.flatMap(UUID.init(uuidString:)),
                    turnID: event.turnID.flatMap(UUID.init(uuidString:)),
                    signal: signal,
                    reasonTags: tags,
                    note: event.note,
                    model: event.model,
                    coachVersion: event.coachVersion,
                    moveID: event.moveID,
                    createdAt: event.createdAt
                )
            }
        }) ?? []
    }

    public func deleteFeedback(id: UUID) async {
        try? withContext { context -> Void in
            let matches: [ReadDeepFeedbackEvent] = try fetch(
                ReadDeepFeedbackEvent.self,
                entity: "FeedbackEvent",
                context: context,
                predicate: NSPredicate(format: "id == %@", id.uuidString)
            )
            for event in matches { context.delete(event) }
            try save(context)
        }
    }

    public func eraseAllFeedback() async -> Int {
        (try? withContext { context -> Int in
            let events: [ReadDeepFeedbackEvent] = try fetch(
                ReadDeepFeedbackEvent.self,
                entity: "FeedbackEvent",
                context: context
            )
            for event in events { context.delete(event) }
            try save(context)
            return events.count
        }) ?? 0
    }

    // MARK: ReaderCaseLogging

    public func logReaderCase(_ readerCase: ReaderCase) async {
        try? withContext { context -> Void in
            let entity = try insert(ReadDeepReaderCase.self, entity: "ReaderCase", context: context)
            entity.id = readerCase.id.uuidString
            entity.turnID = readerCase.turnID?.uuidString
            entity.sessionID = readerCase.sessionID?.uuidString
            entity.profile = readerCase.profile.rawValue
            entity.stage = readerCase.stage.rawValue
            entity.moveID = readerCase.moveID
            entity.signal = readerCase.signal.rawValue
            entity.situation = readerCase.situation
            entity.createdAt = readerCase.createdAt
            try save(context)
            let all: [ReadDeepReaderCase] = try fetch(
                ReadDeepReaderCase.self,
                entity: "ReaderCase",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: true)]
            )
            if all.count > ReaderCaseLimit.maxStored {
                for event in all.prefix(all.count - ReaderCaseLimit.maxStored) { context.delete(event) }
                try save(context)
            }
        }
    }

    public func readerCases() async -> [ReaderCase] {
        (try? withContext { context -> [ReaderCase] in
            let events: [ReadDeepReaderCase] = try fetch(
                ReadDeepReaderCase.self,
                entity: "ReaderCase",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: false)]
            )
            return events.compactMap { event in
                guard
                    let id = UUID(uuidString: event.id),
                    let profile = GenreProfile(rawValue: event.profile),
                    let stage = ReadingStage(rawValue: event.stage),
                    let signal = FeedbackSignal(rawValue: event.signal)
                else { return nil }
                return ReaderCase(
                    id: id,
                    turnID: event.turnID.flatMap(UUID.init(uuidString:)),
                    sessionID: event.sessionID.flatMap(UUID.init(uuidString:)),
                    profile: profile,
                    stage: stage,
                    moveID: event.moveID,
                    signal: signal,
                    situation: event.situation,
                    createdAt: event.createdAt
                )
            }
        }) ?? []
    }

    public func deleteReaderCase(id: UUID) async {
        try? withContext { context -> Void in
            let matches: [ReadDeepReaderCase] = try fetch(
                ReadDeepReaderCase.self,
                entity: "ReaderCase",
                context: context,
                predicate: NSPredicate(format: "id == %@", id.uuidString)
            )
            for event in matches { context.delete(event) }
            try save(context)
        }
    }

    public func eraseAllReaderCases() async -> Int {
        (try? withContext { context -> Int in
            let events: [ReadDeepReaderCase] = try fetch(
                ReadDeepReaderCase.self,
                entity: "ReaderCase",
                context: context
            )
            for event in events { context.delete(event) }
            try save(context)
            return events.count
        }) ?? 0
    }

    // MARK: SafetyEventLogging

    public func logSafety(_ record: SafetyEventRecord) async {
        try? withContext { context -> Void in
            let event = try insert(ReadDeepSafetyEvent.self, entity: "SafetyEvent", context: context)
            event.id = record.id.uuidString
            event.sessionID = record.sessionID?.uuidString
            event.turnID = record.turnID?.uuidString
            event.category = record.category.rawValue
            event.status = record.status
            event.note = record.note
            event.createdAt = record.createdAt
            try save(context)
        }
    }

    public func safetyEvents() async -> [SafetyEventRecord] {
        (try? withContext { context -> [SafetyEventRecord] in
            let events: [ReadDeepSafetyEvent] = try fetch(
                ReadDeepSafetyEvent.self,
                entity: "SafetyEvent",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: false)]
            )
            return events.compactMap { event in
                guard
                    let id = UUID(uuidString: event.id),
                    let category = SafetyCategory(rawValue: event.category)
                else { return nil }
                return SafetyEventRecord(
                    id: id,
                    sessionID: event.sessionID.flatMap(UUID.init(uuidString:)),
                    turnID: event.turnID.flatMap(UUID.init(uuidString:)),
                    category: category,
                    status: event.status,
                    note: event.note,
                    createdAt: event.createdAt
                )
            }
        }) ?? []
    }

    public func eraseAllSafety() async -> Int {
        (try? withContext { context -> Int in
            let events: [ReadDeepSafetyEvent] = try fetch(
                ReadDeepSafetyEvent.self,
                entity: "SafetyEvent",
                context: context
            )
            for event in events { context.delete(event) }
            try save(context)
            return events.count
        }) ?? 0
    }

    public func pruneSafety(olderThan cutoff: Date) async -> Int {
        (try? withContext { context -> Int in
            let expired: [ReadDeepSafetyEvent] = try fetch(
                ReadDeepSafetyEvent.self,
                entity: "SafetyEvent",
                context: context,
                predicate: NSPredicate(format: "createdAt < %@", cutoff as NSDate)
            )
            for event in expired { context.delete(event) }
            try save(context)
            return expired.count
        }) ?? 0
    }

    // MARK: EventLogging

    public func log(_ name: AnalyticsEventName, props: [String: String]) async {
        let sanitized = AnalyticsSanitizer.sanitize(props)
        let propsJSON = (try? JSONSerialization.data(withJSONObject: sanitized, options: [.sortedKeys]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        try? withContext { context -> Void in
            let event = try insert(ReadDeepAnalyticsEvent.self, entity: "AnalyticsEvent", context: context)
            event.id = UUID().uuidString
            event.name = name.rawValue
            event.propsJSON = propsJSON
            event.schemaVersion = 1
            event.createdAt = Date()
            try save(context)
        }
    }

    public func all() async -> [AnalyticsRecord] {
        (try? withContext { context -> [AnalyticsRecord] in
            let events: [ReadDeepAnalyticsEvent] = try fetch(
                ReadDeepAnalyticsEvent.self,
                entity: "AnalyticsEvent",
                context: context,
                sort: [NSSortDescriptor(key: "createdAt", ascending: true)]
            )
            return events.compactMap { event in
                guard
                    let name = AnalyticsEventName(rawValue: event.name),
                    let id = UUID(uuidString: event.id)
                else { return nil }
                let props = (event.propsJSON.data(using: .utf8))
                    .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
                return AnalyticsRecord(
                    id: id,
                    name: name,
                    props: props,
                    schemaVersion: Int(event.schemaVersion),
                    createdAt: event.createdAt
                )
            }
        }) ?? []
    }

    public func eraseAll() async -> Int {
        (try? withContext { context -> Int in
            let events: [ReadDeepAnalyticsEvent] = try fetch(
                ReadDeepAnalyticsEvent.self,
                entity: "AnalyticsEvent",
                context: context
            )
            for event in events { context.delete(event) }
            try save(context)
            return events.count
        }) ?? 0
    }

    public func prune(olderThan cutoff: Date) async -> Int {
        (try? withContext { context -> Int in
            let expired: [ReadDeepAnalyticsEvent] = try fetch(
                ReadDeepAnalyticsEvent.self,
                entity: "AnalyticsEvent",
                context: context,
                predicate: NSPredicate(format: "createdAt < %@", cutoff as NSDate)
            )
            for event in expired { context.delete(event) }
            try save(context)
            return expired.count
        }) ?? 0
    }
}

// MARK: - In-memory doubles

public actor InMemoryShelfRepository: ShelfRepository {
    private let activeReadingLimit: Int
    private var storedEntries: [ShelfEntrySnapshot] = []
    private var chapterTitlesByBook: [UUID: [String]] = [:]

    public init(books: [BookSnapshot] = []) {
        self.activeReadingLimit = SessionLimits.default.maxActiveBooks
        self.storedEntries = books.map {
            ShelfEntrySnapshot(book: $0, status: .wantToRead)
        }
    }

    public func entries() async throws -> [ShelfEntrySnapshot] {
        storedEntries
    }

    public func add(_ book: BookSnapshot) async throws -> ShelfEntrySnapshot {
        if let existing = storedEntries.first(where: { $0.book.id == book.id }) {
            return existing
        }
        let entry = ShelfEntrySnapshot(book: book, status: .wantToRead)
        storedEntries.append(entry)
        return entry
    }

    public func setStatus(entryID: UUID, status: ShelfStatus) async throws {
        guard let index = storedEntries.firstIndex(where: { $0.id == entryID }) else {
            throw ShelfError.entryNotFound(entryID)
        }
        if status == .reading, storedEntries[index].status != .reading {
            let activeCount = storedEntries.filter { $0.status == .reading }.count
            guard activeCount < activeReadingLimit else {
                throw ShelfError.activeReadingLimitReached(limit: activeReadingLimit)
            }
        }
        storedEntries[index].status = status
    }

    public func setProgress(entryID: UUID, chapter: Int) async throws {
        guard let index = storedEntries.firstIndex(where: { $0.id == entryID }) else {
            throw ShelfError.entryNotFound(entryID)
        }
        storedEntries[index].progressChapter = max(0, chapter)
    }

    public func remove(entryID: UUID) async throws {
        storedEntries.removeAll { $0.id == entryID }
    }

    public func chapterTitles(for bookID: UUID) async throws -> [String]? {
        chapterTitlesByBook[bookID]
    }

    public func setChapterTitles(_ titles: [String], for bookID: UUID) async throws {
        chapterTitlesByBook[bookID] = titles
    }

    public func eraseAllBooks() async throws {
        storedEntries.removeAll()
        chapterTitlesByBook.removeAll()
    }
}

public actor InMemorySessionRepository: SessionRepository {
    private var sessions: [UUID: SessionSnapshot] = [:]
    private var storedTurns: [UUID: [TurnSnapshot]] = [:]

    public init() {}

    public func createSession(bookID: UUID, goal: String?, profile: ProfileContext) async throws -> SessionSnapshot {
        let session = SessionSnapshot(bookID: bookID, goal: goal, profile: profile)
        sessions[session.id] = session
        storedTurns[session.id] = []
        return session
    }

    public func session(id: UUID) async throws -> SessionSnapshot? {
        sessions[id]
    }

    public func append(_ turn: TurnSnapshot, to sessionID: UUID) async throws {
        var bucket = storedTurns[sessionID] ?? []
        bucket.append(turn)
        storedTurns[sessionID] = bucket
        if var session = sessions[sessionID] {
            session.turnCount = bucket.count
            sessions[sessionID] = session
        }
    }

    public func turns(in sessionID: UUID) async throws -> [TurnSnapshot] {
        storedTurns[sessionID] ?? []
    }

    public func advanceStage(_ stage: ReadingStage, for sessionID: UUID) async throws {
        guard var session = sessions[sessionID] else { return }
        session.stage = stage
        sessions[sessionID] = session
    }

    public func finish(sessionID: UUID) async throws {
        guard var session = sessions[sessionID] else { return }
        session.isFinished = true
        sessions[sessionID] = session
    }

    public func setGoal(_ goal: String?, for sessionID: UUID) async throws {
        guard var session = sessions[sessionID] else { return }
        let trimmed = goal?.trimmingCharacters(in: .whitespacesAndNewlines)
        session.goal = (trimmed?.isEmpty ?? true) ? nil : trimmed
        sessions[sessionID] = session
    }

    public func allSessions() async throws -> [SessionSnapshot] {
        sessions.values.sorted { $0.createdAt > $1.createdAt }
    }

    public func deleteSession(id: UUID) async throws {
        sessions.removeValue(forKey: id)
        storedTurns.removeValue(forKey: id)
    }

    public func eraseAllSessions() async throws {
        sessions.removeAll()
        storedTurns.removeAll()
    }

    public func pruneTurns(olderThan cutoff: Date) async throws -> Int {
        var removed = 0
        var keptBySession: [UUID: [TurnSnapshot]] = [:]
        for (sessionID, turns) in storedTurns {
            let kept = turns.filter { $0.createdAt >= cutoff }
            removed += turns.count - kept.count
            keptBySession[sessionID] = kept
        }
        storedTurns = keptBySession
        for (sessionID, kept) in keptBySession {
            if var session = sessions[sessionID] {
                session.turnCount = kept.count
                sessions[sessionID] = session
            }
        }
        return removed
    }
}

public actor InMemoryCardRepository: CardRepository {
    private struct Draft {
        var card: CardSnapshot
        var sourceTurnIDs: [UUID]
    }

    private struct Review {
        var id: UUID
        var cardID: UUID
        var versionID: UUID
        var stance: ReviewStance
        var note: String?
        var createdAt: Date
    }

    private static let localDeviceID = "local"

    private var draftsByID: [UUID: Draft] = [:]
    private var draftOrder: [UUID] = []
    private var confirmedByID: [UUID: CardSnapshot] = [:]
    private var confirmedOrder: [UUID] = []
    private var versionsByCardID: [UUID: [CardVersionSnapshot]] = [:]
    private var reviews: [Review] = []
    private var deletedAtByID: [UUID: Date] = [:]

    public init() {}

    /// Mirrors `ReadDeepStore.cards(bookID:)`: `nil` is every confirmed card, a
    /// book id narrows to that book, and both keep newest-first order.
    public func cards(bookID: UUID?) async throws -> [CardSnapshot] {
        confirmedOrder
            .reversed()
            .compactMap { confirmedByID[$0] }
            .filter { deletedAtByID[$0.id] == nil }
            .filter { bookID == nil || $0.bookID == bookID }
    }

    public func drafts() async throws -> [CardSnapshot] {
        draftOrder
            .reversed()
            .compactMap { draftsByID[$0]?.card }
    }

    public func saveDraft(_ card: CardSnapshot, sourceTurnIDs: [UUID]) async throws {
        var draft = card
        if draft.bookID == nil {
            // Same rule as the Core Data `apply`: a rewrite without a book keeps it.
            draft.bookID = draftsByID[card.id]?.card.bookID
        }
        if draftsByID[card.id] == nil {
            draftOrder.append(card.id)
        }
        draftsByID[card.id] = Draft(card: draft, sourceTurnIDs: sourceTurnIDs)
    }

    public func confirmDraft(cardID: UUID) async throws -> CardSnapshot {
        guard let draft = draftsByID.removeValue(forKey: cardID) else {
            throw CoreError.invalidContext("draft not found: \(cardID)")
        }
        draftOrder.removeAll { $0 == cardID }

        var confirmed = draft.card
        confirmed.version = 1
        confirmedByID[cardID] = confirmed
        confirmedOrder.append(cardID)
        deletedAtByID.removeValue(forKey: cardID)

        let version = CardVersionSnapshot(
            cardID: cardID,
            parentVersionID: nil,
            contentHash: CardDraftValidator().contentHash(of: confirmed),
            deviceID: Self.localDeviceID,
            snapshot: confirmed
        )
        versionsByCardID[cardID] = [version]
        return confirmed
    }

    public func editCard(cardID: UUID, with content: CardSnapshot, deviceID: String) async throws -> CardSnapshot {
        guard let existing = confirmedByID[cardID], deletedAtByID[cardID] == nil else {
            throw CoreError.invalidContext("confirmed card not found: \(cardID)")
        }
        let existingVersions = versionsByCardID[cardID] ?? []
        let parent = existingVersions.last

        if let requestedBook = content.bookID, requestedBook != existing.bookID {
            throw CoreError.invalidContext("a card cannot move to another book")
        }
        var updated = content
        updated.id = cardID
        updated.version = (parent?.snapshot.version ?? existing.version) + 1
        if updated.bookID == nil {
            updated.bookID = existing.bookID
        }
        confirmedByID[cardID] = updated

        let version = CardVersionSnapshot(
            cardID: cardID,
            parentVersionID: parent?.id,
            contentHash: CardDraftValidator().contentHash(of: updated),
            deviceID: deviceID,
            snapshot: updated
        )
        versionsByCardID[cardID, default: []].append(version)
        return updated
    }

    public func versions(of cardID: UUID) async throws -> [CardVersionSnapshot] {
        versionsByCardID[cardID] ?? []
    }

    public func review(cardID: UUID, versionID: UUID, stance: ReviewStance, note: String?) async throws {
        reviews.append(
            Review(
                id: UUID(),
                cardID: cardID,
                versionID: versionID,
                stance: stance,
                note: note,
                createdAt: Date()
            )
        )
    }

    public func reviews(of cardID: UUID) async throws -> [CardReviewRecord] {
        reviews
            .filter { $0.cardID == cardID }
            .sorted { $0.createdAt > $1.createdAt }
            .map {
                CardReviewRecord(
                    id: $0.id,
                    cardID: $0.cardID,
                    versionID: $0.versionID,
                    stance: $0.stance,
                    note: $0.note,
                    createdAt: $0.createdAt
                )
            }
    }

    public func deleteCard(cardID: UUID) async throws {
        guard confirmedByID[cardID] != nil else { return }
        deletedAtByID[cardID] = Date()
    }

    public func deletedCards() async throws -> [DeletedCardRecord] {
        deletedAtByID.compactMap { id, deletedAt in
            guard let card = confirmedByID[id] else { return nil }
            return DeletedCardRecord(card: card, deletedAt: deletedAt)
        }
        .sorted { $0.deletedAt > $1.deletedAt }
    }

    public func restoreCard(cardID: UUID) async throws {
        guard confirmedByID[cardID] != nil else {
            throw CoreError.invalidContext("confirmed card not found: \(cardID)")
        }
        deletedAtByID.removeValue(forKey: cardID)
    }

    public func purgeDeletedCards(olderThan cutoff: Date) async throws -> Int {
        let expired = deletedAtByID.filter { $0.value < cutoff }.map(\.key)
        for id in expired {
            deletedAtByID.removeValue(forKey: id)
            confirmedByID.removeValue(forKey: id)
            confirmedOrder.removeAll { $0 == id }
            versionsByCardID.removeValue(forKey: id)
            reviews.removeAll { $0.cardID == id }
        }
        return expired.count
    }

    public func eraseAllCards() async throws {
        draftsByID.removeAll()
        draftOrder.removeAll()
        confirmedByID.removeAll()
        confirmedOrder.removeAll()
        versionsByCardID.removeAll()
        reviews.removeAll()
        deletedAtByID.removeAll()
    }
}

public actor InMemoryCoachNoteRepository: CoachNoteRepository {
    private var notesByID: [UUID: CoachNoteSnapshot] = [:]
    private var noteOrder: [UUID] = []

    public init() {}

    public func notes() async throws -> [CoachNoteSnapshot] {
        noteOrder.compactMap { notesByID[$0] }
    }

    public func save(_ note: CoachNoteSnapshot) async throws {
        if notesByID[note.id] == nil {
            noteOrder.append(note.id)
        }
        notesByID[note.id] = note
    }

    public func remove(id: UUID) async throws {
        notesByID.removeValue(forKey: id)
        noteOrder.removeAll { $0 == id }
    }
}

public actor InMemoryFeedbackLog: FeedbackLogging {
    private var records: [FeedbackRecord] = []

    public init() {}

    public func logFeedback(_ record: FeedbackRecord) async {
        records.append(record)
    }

    public func feedbackEvents() async -> [FeedbackRecord] {
        records.sorted { $0.createdAt > $1.createdAt }
    }

    public func deleteFeedback(id: UUID) async {
        records.removeAll { $0.id == id }
    }

    public func eraseAllFeedback() async -> Int {
        let count = records.count
        records.removeAll()
        return count
    }
}

public actor InMemorySafetyLog: SafetyEventLogging {
    private var records: [SafetyEventRecord] = []

    public init() {}

    public func logSafety(_ record: SafetyEventRecord) async {
        records.append(record)
    }

    public func safetyEvents() async -> [SafetyEventRecord] {
        records.sorted { $0.createdAt > $1.createdAt }
    }

    public func pruneSafety(olderThan cutoff: Date) async -> Int {
        let before = records.count
        records.removeAll { $0.createdAt < cutoff }
        return before - records.count
    }

    public func eraseAllSafety() async -> Int {
        let count = records.count
        records.removeAll()
        return count
    }
}

public actor InMemoryAnalytics: EventLogging {
    private var records: [AnalyticsRecord] = []

    public init() {}

    public func log(_ name: AnalyticsEventName, props: [String: String]) async {
        records.append(AnalyticsRecord(name: name, props: AnalyticsSanitizer.sanitize(props)))
    }

    public func all() async -> [AnalyticsRecord] { records }

    public func prune(olderThan cutoff: Date) async -> Int {
        let before = records.count
        records.removeAll { $0.createdAt < cutoff }
        return before - records.count
    }

    public func eraseAll() async -> Int {
        let count = records.count
        records.removeAll()
        return count
    }
}

public actor InMemoryReaderCaseLog: ReaderCaseLogging {
    private var records: [ReaderCase] = []

    public init() {}

    public func logReaderCase(_ readerCase: ReaderCase) async {
        records.append(readerCase)
        if records.count > ReaderCaseLimit.maxStored {
            records.sort { $0.createdAt > $1.createdAt }
            records.removeLast(records.count - ReaderCaseLimit.maxStored)
        }
    }

    public func readerCases() async -> [ReaderCase] {
        records.sorted { $0.createdAt > $1.createdAt }
    }

    public func deleteReaderCase(id: UUID) async {
        records.removeAll { $0.id == id }
    }

    public func eraseAllReaderCases() async -> Int {
        let count = records.count
        records.removeAll()
        return count
    }
}
