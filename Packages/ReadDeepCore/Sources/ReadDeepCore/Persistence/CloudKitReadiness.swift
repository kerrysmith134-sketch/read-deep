import CoreData
import Foundation

// =============================================================================
// CloudKit readiness audit (SPEC-v0.5.md §1).
//
// `NSPersistentCloudKitContainer` has hard schema rules and fails at runtime,
// not at compile time. This audit makes the rules executable so a schema change
// that would break sync is caught by `swift test` instead of by a tester.
// =============================================================================

public struct CloudKitModelIssue: Equatable, Sendable, CustomStringConvertible {
    public enum Kind: String, Sendable {
        /// CloudKit requires every attribute to be optional or to have a default.
        case nonOptionalAttribute
        /// Transformable attributes are not supported by CloudKit.
        case transformableAttribute
        /// Relationships must be optional.
        case requiredRelationship
        /// Every relationship must have an inverse.
        case missingInverse
        /// Unique constraints are not supported with CloudKit.
        case uniqueConstraint
    }

    public let entity: String
    public let kind: Kind
    public let detail: String

    public init(entity: String, kind: Kind, detail: String) {
        self.entity = entity
        self.kind = kind
        self.detail = detail
    }

    public var description: String { "\(entity): \(kind.rawValue) — \(detail)" }
}

public enum CloudKitReadiness {
    /// Returns every rule violation, sorted by entity then kind. Empty means the
    /// model is allowed to back an `NSPersistentCloudKitContainer`.
    public static func audit(_ model: NSManagedObjectModel) -> [CloudKitModelIssue] {
        var issues: [CloudKitModelIssue] = []

        for entity in model.entities {
            let name = entity.name ?? "<unnamed>"

            if !entity.uniquenessConstraints.isEmpty {
                issues.append(
                    CloudKitModelIssue(
                        entity: name,
                        kind: .uniqueConstraint,
                        detail: "uniqueness constraints = \(entity.uniquenessConstraints.count)"
                    )
                )
            }

            for attribute in entity.properties.compactMap({ $0 as? NSAttributeDescription }) {
                if !attribute.isOptional, attribute.defaultValue == nil {
                    issues.append(
                        CloudKitModelIssue(
                            entity: name,
                            kind: .nonOptionalAttribute,
                            detail: attribute.name
                        )
                    )
                }
                if attribute.attributeType == .transformableAttributeType {
                    issues.append(
                        CloudKitModelIssue(
                            entity: name,
                            kind: .transformableAttribute,
                            detail: attribute.name
                        )
                    )
                }
            }

            for relationship in entity.properties.compactMap({ $0 as? NSRelationshipDescription }) {
                if !relationship.isOptional {
                    issues.append(
                        CloudKitModelIssue(
                            entity: name,
                            kind: .requiredRelationship,
                            detail: relationship.name
                        )
                    )
                }
                if relationship.inverseRelationship == nil {
                    issues.append(
                        CloudKitModelIssue(
                            entity: name,
                            kind: .missingInverse,
                            detail: relationship.name
                        )
                    )
                }
            }
        }

        return issues.sorted {
            ($0.entity, $0.kind.rawValue, $0.detail) < ($1.entity, $1.kind.rawValue, $1.detail)
        }
    }
}
