import CoreData
import Foundation

// =============================================================================
// Programmatic Core Data model (P1).
//
// Kept in code instead of a .xcdatamodeld so the model can be unit-tested and
// the app target can compile the same sources without Xcode resources.
//
// CloudKit-oriented constraints are followed even though v0.1 does not sync:
// relationships are optional with inverses, unordered to-many ordering uses an
// explicit `sortIndex`, and scalar attributes have defaults.
//
// MIGRATION RULE — a store file is created on the first launch and SQLite only
// gets Core Data's *lightweight* migration. That migration can add attributes;
// it cannot drop them, rename them, make an optional attribute required, or
// change an attribute's type. So, for this model:
//
//   * ONLY ADD NEW OPTIONAL ATTRIBUTES (or optional/new relationships).
//   * NEVER delete, rename, retype or tighten an existing property.
//   * NEVER add a uniqueness constraint (CloudKit does not support it either).
//
// Storing the book association as an optional `bookID` string is part of that
// rule: the column already exists in shipped stores, so its type stays as is
// and the UUID conversion happens in the snapshot mapping below.
// =============================================================================

// MARK: - Managed objects

@objc(ReadDeepBook)
final class ReadDeepBook: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var title: String
    @NSManaged var author: String
    @NSManaged var genre: String
    @NSManaged var subgenre: String?
    @NSManaged var isbn: String?
    @NSManaged var workKey: String?
    @NSManaged var pinyin: String?
    @NSManaged var pinyinInitials: String?
    @NSManaged var hotScore: Double
    @NSManaged var createdAt: Date
    /// JSON array of chapter titles; optional via lightweight migration.
    @NSManaged var chaptersJSON: String?
    @NSManaged var shelfEntries: Set<ReadDeepShelfEntry>
    @NSManaged var sessions: Set<ReadDeepSession>
}

@objc(ReadDeepShelfEntry)
final class ReadDeepShelfEntry: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var status: String
    @NSManaged var progressChapter: Int32
    @NSManaged var lastOpenedAt: Date?
    @NSManaged var createdAt: Date
    @NSManaged var book: ReadDeepBook?
}

@objc(ReadDeepSession)
final class ReadDeepSession: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var bookID: String?
    @NSManaged var goal: String?
    @NSManaged var profileJSON: String?
    @NSManaged var stage: String
    @NSManaged var turnCount: Int32
    @NSManaged var isFinished: Bool
    @NSManaged var createdAt: Date
    @NSManaged var book: ReadDeepBook?
    @NSManaged var turns: Set<ReadDeepTurn>
}

@objc(ReadDeepTurn)
final class ReadDeepTurn: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var role: String
    @NSManaged var content: String
    @NSManaged var status: String
    @NSManaged var stage: String?
    @NSManaged var createdAt: Date
    @NSManaged var sortIndex: Int32
    @NSManaged var session: ReadDeepSession?
}

@objc(ReadDeepThoughtCard)
final class ReadDeepThoughtCard: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var title: String
    @NSManaged var expression: String
    @NSManaged var judgment: String
    @NSManaged var evidence: String
    @NSManaged var openQuestion: String
    @NSManaged var transfer: String
    @NSManaged var version: Int32
    @NSManaged var status: String
    /// UUID string of the owning book; optional because rows written before the
    /// card/book association existed have no value (see MIGRATION RULE above:
    /// the type is frozen, the UUID conversion lives in `snapshot`/`apply`).
    @NSManaged var bookID: String?
    @NSManaged var sessionID: String?
    @NSManaged var sourceTurnIDsJSON: String?
    @NSManaged var confirmedAt: Date?
    @NSManaged var deletedAt: Date?
    @NSManaged var createdAt: Date
    @NSManaged var versions: Set<ReadDeepCardVersion>
}

@objc(ReadDeepCardVersion)
final class ReadDeepCardVersion: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var cardID: String
    @NSManaged var parentVersionID: String?
    @NSManaged var contentHash: String
    @NSManaged var deviceID: String
    @NSManaged var snapshotJSON: String
    @NSManaged var sortIndex: Int32
    @NSManaged var createdAt: Date
    @NSManaged var card: ReadDeepThoughtCard?
}

@objc(ReadDeepReviewEvent)
final class ReadDeepReviewEvent: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var cardID: String
    @NSManaged var versionID: String
    @NSManaged var stance: String
    @NSManaged var note: String?
    @NSManaged var createdAt: Date
}

@objc(ReadDeepFeedbackEvent)
final class ReadDeepFeedbackEvent: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var sessionID: String?
    @NSManaged var turnID: String?
    @NSManaged var signal: String
    @NSManaged var reasonTagsJSON: String
    @NSManaged var note: String?
    @NSManaged var model: String?
    @NSManaged var coachVersion: String?
    @NSManaged var moveID: String?
    @NSManaged var createdAt: Date
}

@objc(ReadDeepReaderCase)
final class ReadDeepReaderCase: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var turnID: String?
    @NSManaged var sessionID: String?
    @NSManaged var profile: String
    @NSManaged var stage: String
    @NSManaged var moveID: String
    @NSManaged var signal: String
    @NSManaged var situation: String
    @NSManaged var createdAt: Date
}

@objc(ReadDeepSafetyEvent)
final class ReadDeepSafetyEvent: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var sessionID: String?
    @NSManaged var turnID: String?
    @NSManaged var category: String
    @NSManaged var status: String
    @NSManaged var note: String?
    @NSManaged var createdAt: Date
}

@objc(ReadDeepAnalyticsEvent)
final class ReadDeepAnalyticsEvent: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var name: String
    @NSManaged var propsJSON: String
    @NSManaged var schemaVersion: Int32
    @NSManaged var createdAt: Date
}

@objc(ReadDeepCoachNote)
final class ReadDeepCoachNote: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var text: String
    @NSManaged var enabled: Bool
    @NSManaged var createdAt: Date
}

// MARK: - Snapshot mapping

extension ReadDeepBook {
    var snapshot: BookSnapshot {
        BookSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            title: title,
            author: author,
            genre: GenreProfile(rawValue: genre) ?? .practical,
            subgenre: subgenre,
            isbn: isbn,
            workKey: workKey,
            pinyin: pinyin,
            pinyinInitials: pinyinInitials,
            hotScore: hotScore
        )
    }
}

extension ReadDeepShelfEntry {
    var snapshot: ShelfEntrySnapshot? {
        guard let book else { return nil }
        return ShelfEntrySnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            book: book.snapshot,
            status: ShelfStatus(rawValue: status) ?? .wantToRead,
            progressChapter: Int(progressChapter),
            lastOpenedAt: lastOpenedAt
        )
    }
}

extension ReadDeepSession {
    var snapshot: SessionSnapshot {
        SessionSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            bookID: bookID.flatMap(UUID.init(uuidString:)) ?? UUID(),
            goal: goal,
            profile: Self.decodeProfile(profileJSON),
            stage: ReadingStage(rawValue: stage) ?? .retell,
            turnCount: Int(turnCount),
            isFinished: isFinished,
            createdAt: createdAt
        )
    }

    static func decodeProfile(_ json: String?) -> ProfileContext {
        guard let json,
              let data = json.data(using: .utf8),
              let profile = try? JSONDecoder().decode(ProfileContext.self, from: data)
        else {
            return ProfileContext(genre: .practical)
        }
        return profile
    }

    static func encodeProfile(_ profile: ProfileContext) -> String {
        guard let data = try? JSONEncoder().encode(profile),
              let json = String(data: data, encoding: .utf8)
        else {
            return ""
        }
        return json
    }
}

extension ReadDeepTurn {
    var snapshot: TurnSnapshot {
        TurnSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            role: TurnRole(rawValue: role) ?? .user,
            content: content,
            status: TurnStatus(rawValue: status) ?? .complete,
            stage: stage.flatMap(ReadingStage.init(rawValue:)),
            createdAt: createdAt
        )
    }
}

extension ReadDeepThoughtCard {
    var snapshot: CardSnapshot {
        CardSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            title: title,
            expression: expression,
            judgment: judgment,
            evidence: evidence,
            openQuestion: openQuestion,
            transfer: transfer,
            version: Int(version),
            bookID: bookID.flatMap(UUID.init(uuidString:))
        )
    }

    /// Writes the five editable fields and the version. The book association is
    /// only overwritten when the incoming card names a book, so re-saving a
    /// draft or editing a card from a five-field editor cannot orphan it.
    func apply(_ card: CardSnapshot) {
        title = card.title
        expression = card.expression
        judgment = card.judgment
        evidence = card.evidence
        openQuestion = card.openQuestion
        transfer = card.transfer
        version = Int32(card.version)
        if let bookID = card.bookID {
            self.bookID = bookID.uuidString
        }
    }
}

extension ReadDeepCardVersion {
    var snapshot: CardVersionSnapshot {
        CardVersionSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            cardID: UUID(uuidString: cardID) ?? UUID(),
            parentVersionID: parentVersionID.flatMap(UUID.init(uuidString:)),
            contentHash: contentHash,
            deviceID: deviceID,
            createdAt: createdAt,
            snapshot: Self.decodeSnapshot(snapshotJSON, fallbackID: cardID)
        )
    }

    static func decodeSnapshot(_ json: String, fallbackID: String) -> CardSnapshot {
        guard let data = json.data(using: .utf8),
              let card = try? JSONDecoder().decode(CardSnapshot.self, from: data)
        else {
            return CardSnapshot(id: UUID(uuidString: fallbackID) ?? UUID())
        }
        return card
    }

    static func encodeSnapshot(_ card: CardSnapshot) -> String {
        guard let data = try? JSONEncoder().encode(card),
              let json = String(data: data, encoding: .utf8)
        else {
            return "{}"
        }
        return json
    }
}

extension ReadDeepCoachNote {
    var snapshot: CoachNoteSnapshot {
        CoachNoteSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            text: text,
            enabled: enabled
        )
    }
}

// MARK: - Model factory

enum ReadDeepModel {
    static func make() -> NSManagedObjectModel {
        let books = entity("Book", ReadDeepBook.self, attributes: [
            string("id"), string("title"), string("author"), string("genre"),
            optionalString("subgenre"), optionalString("isbn"), optionalString("workKey"),
            optionalString("pinyin"), optionalString("pinyinInitials"),
            double("hotScore", default: 0), date("createdAt"), optionalString("chaptersJSON"),
        ])

        let shelfEntries = entity("ShelfEntry", ReadDeepShelfEntry.self, attributes: [
            string("id", default: ""), string("status", default: ShelfStatus.wantToRead.rawValue),
            int("progressChapter", default: 0), optionalDate("lastOpenedAt"), date("createdAt"),
        ])

        let sessions = entity("ReadingSession", ReadDeepSession.self, attributes: [
            string("id"), optionalString("bookID"), optionalString("goal"), optionalString("profileJSON"),
            string("stage", default: ReadingStage.retell.rawValue),
            int("turnCount", default: 0), bool("isFinished", default: false), date("createdAt"),
        ])

        let turns = entity("Turn", ReadDeepTurn.self, attributes: [
            string("id"), string("role"), string("content"),
            string("status", default: TurnStatus.complete.rawValue),
            optionalString("stage"), date("createdAt"), int("sortIndex", default: 0),
        ])

        let cards = entity("ThoughtCard", ReadDeepThoughtCard.self, attributes: [
            string("id"), string("title", default: ""), string("expression", default: ""),
            string("judgment", default: ""), string("evidence", default: ""),
            string("openQuestion", default: ""), string("transfer", default: ""),
            int("version", default: 1), string("status", default: "draft"),
            optionalString("bookID"), optionalString("sessionID"), optionalString("sourceTurnIDsJSON"),
            optionalDate("confirmedAt"), optionalDate("deletedAt"), date("createdAt"),
        ])

        let versions = entity("CardVersion", ReadDeepCardVersion.self, attributes: [
            string("id"), string("cardID"), optionalString("parentVersionID"),
            string("contentHash"), string("deviceID", default: "local"),
            string("snapshotJSON", default: "{}"), int("sortIndex", default: 0), date("createdAt"),
        ])

        let reviews = entity("ReviewEvent", ReadDeepReviewEvent.self, attributes: [
            string("id"), string("cardID"), string("versionID"), string("stance"),
            optionalString("note"), date("createdAt"),
        ])

        let notes = entity("CoachNote", ReadDeepCoachNote.self, attributes: [
            string("id"), string("text"), bool("enabled", default: true), date("createdAt"),
        ])

        let entryBook = relationship("book", to: books)
        let entryBookInverse = relationship("shelfEntries", to: shelfEntries, toMany: true, inverse: entryBook)
        entryBook.inverseRelationship = entryBookInverse
        shelfEntries.properties = shelfEntries.properties + [entryBook]
        books.properties = books.properties + [entryBookInverse]

        let sessionBook = relationship("book", to: books)
        let sessionBookInverse = relationship("sessions", to: sessions, toMany: true, inverse: sessionBook)
        sessionBook.inverseRelationship = sessionBookInverse
        sessions.properties = sessions.properties + [sessionBook]
        books.properties = books.properties + [sessionBookInverse]

        let turnSession = relationship("session", to: sessions)
        let turnSessionInverse = relationship("turns", to: turns, toMany: true, inverse: turnSession)
        turnSession.inverseRelationship = turnSessionInverse
        turns.properties = turns.properties + [turnSession]
        sessions.properties = sessions.properties + [turnSessionInverse]

        let cardVersions = relationship("versions", to: versions, toMany: true)
        let versionCard = relationship("card", to: cards, inverse: cardVersions)
        cardVersions.inverseRelationship = versionCard
        cards.properties = cards.properties + [cardVersions]
        versions.properties = versions.properties + [versionCard]

        let analytics = entity("AnalyticsEvent", ReadDeepAnalyticsEvent.self, attributes: [
            string("id"), string("name"), string("propsJSON", default: "{}"),
            int("schemaVersion", default: 1), date("createdAt"),
        ])

        let safety = entity("SafetyEvent", ReadDeepSafetyEvent.self, attributes: [
            string("id"), optionalString("sessionID"), optionalString("turnID"),
            string("category"), string("status", default: "shown"),
            optionalString("note"), date("createdAt"),
        ])

        let feedback = entity("FeedbackEvent", ReadDeepFeedbackEvent.self, attributes: [
            string("id"), optionalString("sessionID"), optionalString("turnID"),
            string("signal"), string("reasonTagsJSON", default: "[]"),
            optionalString("note"), optionalString("model"), optionalString("coachVersion"),
            optionalString("moveID"), date("createdAt"),
        ])

        let readerCases = entity("ReaderCase", ReadDeepReaderCase.self, attributes: [
            string("id"), optionalString("turnID"), optionalString("sessionID"),
            string("profile"), string("stage"), string("moveID"), string("signal"),
            string("situation", default: ""), date("createdAt"),
        ])

        let model = NSManagedObjectModel()
        model.entities = [
            books, shelfEntries, sessions, turns, cards, versions, reviews, notes,
            analytics, safety, feedback, readerCases,
        ]
        return model
    }

    // MARK: Attribute builders

    private static func entity(
        _ name: String,
        _ type: NSManagedObject.Type,
        attributes: [NSAttributeDescription]
    ) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.managedObjectClassName = NSStringFromClass(type)
        entity.properties = attributes
        return entity
    }

    /// Non-optional locally, but always carries a default so the same model can
    /// back `NSPersistentCloudKitContainer` (CloudKit rejects attributes that are
    /// neither optional nor defaulted).
    private static func string(_ name: String, default defaultValue: String? = nil) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = .stringAttributeType
        attribute.isOptional = false
        attribute.defaultValue = defaultValue ?? ""
        return attribute
    }

    private static func optionalString(_ name: String) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = .stringAttributeType
        attribute.isOptional = true
        return attribute
    }

    private static func int(_ name: String, default defaultValue: Int32) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = .integer32AttributeType
        attribute.isOptional = false
        attribute.defaultValue = defaultValue
        return attribute
    }

    private static func double(_ name: String, default defaultValue: Double) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = .doubleAttributeType
        attribute.isOptional = false
        attribute.defaultValue = defaultValue
        return attribute
    }

    private static func bool(_ name: String, default defaultValue: Bool) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = .booleanAttributeType
        attribute.isOptional = false
        attribute.defaultValue = defaultValue
        return attribute
    }

    private static func date(_ name: String) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = .dateAttributeType
        attribute.isOptional = false
        // Epoch default keeps the model CloudKit-compatible; every insert path
        // overwrites it with a real timestamp.
        attribute.defaultValue = Date(timeIntervalSince1970: 0)
        return attribute
    }

    private static func optionalDate(_ name: String) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = .dateAttributeType
        attribute.isOptional = true
        return attribute
    }

    private static func relationship(
        _ name: String,
        to destination: NSEntityDescription,
        toMany: Bool = false,
        inverse: NSRelationshipDescription? = nil
    ) -> NSRelationshipDescription {
        let relationship = NSRelationshipDescription()
        relationship.name = name
        relationship.destinationEntity = destination
        relationship.isOptional = true
        relationship.minCount = 0
        relationship.maxCount = toMany ? 0 : 1
        relationship.deleteRule = toMany ? .cascadeDeleteRule : .nullifyDeleteRule
        if let inverse { relationship.inverseRelationship = inverse }
        return relationship
    }
}
