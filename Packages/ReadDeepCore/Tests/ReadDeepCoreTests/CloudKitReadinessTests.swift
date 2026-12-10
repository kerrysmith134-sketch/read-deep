import CoreData
import Foundation
import Testing
@testable import ReadDeepCore

// =============================================================================
// CloudKit readiness (v0.4.1)
//
// The production model must satisfy the CloudKit schema rules, and the audit
// itself must catch every rule it claims to enforce.
// =============================================================================

@Suite("CloudKit model readiness")
struct CloudKitReadinessTests {
    @Test("the shipped model satisfies every CloudKit rule")
    func shippedModelIsClean() {
        let issues = CloudKitReadiness.audit(ReadDeepModel.make())
        #expect(issues.isEmpty, "unexpected issues: \(issues.map(\.description))")
    }

    @Test("a required attribute without a default is reported")
    func requiredAttributeReported() {
        let model = makeModel()
        let entity = addEntity("Thing", to: model)
        let attribute = NSAttributeDescription()
        attribute.name = "title"
        attribute.attributeType = .stringAttributeType
        attribute.isOptional = false
        entity.properties = [attribute]

        let issues = CloudKitReadiness.audit(model)
        #expect(issues.map(\.kind) == [.nonOptionalAttribute])
        #expect(issues.first?.detail == "title")
    }

    @Test("an optional attribute is fine")
    func optionalAttributeFine() {
        let model = makeModel()
        let entity = addEntity("Thing", to: model)
        let attribute = NSAttributeDescription()
        attribute.name = "title"
        attribute.attributeType = .stringAttributeType
        attribute.isOptional = true
        entity.properties = [attribute]

        #expect(CloudKitReadiness.audit(model).isEmpty)
    }

    @Test("a transformable attribute is reported")
    func transformableReported() {
        let model = makeModel()
        let entity = addEntity("Thing", to: model)
        let attribute = NSAttributeDescription()
        attribute.name = "blob"
        attribute.attributeType = .transformableAttributeType
        attribute.isOptional = true
        entity.properties = [attribute]

        #expect(CloudKitReadiness.audit(model).map(\.kind) == [.transformableAttribute])
    }

    @Test("a required relationship is reported")
    func requiredRelationshipReported() {
        let model = makeModel()
        let parent = addEntity("Parent", to: model)
        let child = addEntity("Child", to: model)
        let forward = relationship(name: "child", destination: child, optional: false)
        let backward = relationship(name: "parent", destination: parent, optional: true)
        forward.inverseRelationship = backward
        backward.inverseRelationship = forward
        parent.properties = [forward]
        child.properties = [backward]

        let kinds = CloudKitReadiness.audit(model).map(\.kind)
        #expect(kinds.contains(.requiredRelationship))
        #expect(!kinds.contains(.missingInverse))
    }

    @Test("a relationship without an inverse is reported")
    func missingInverseReported() {
        let model = makeModel()
        let parent = addEntity("Parent", to: model)
        let child = addEntity("Child", to: model)
        parent.properties = [relationship(name: "child", destination: child, optional: true)]

        #expect(CloudKitReadiness.audit(model).map(\.kind) == [.missingInverse])
    }

    @Test("a uniqueness constraint is reported")
    func uniqueConstraintReported() {
        let model = makeModel()
        let entity = addEntity("Thing", to: model)
        let attribute = NSAttributeDescription()
        attribute.name = "id"
        attribute.attributeType = .stringAttributeType
        attribute.isOptional = true
        entity.properties = [attribute]
        entity.uniquenessConstraints = [["id"]]

        #expect(CloudKitReadiness.audit(model).map(\.kind) == [.uniqueConstraint])
    }

    @Test("issues are sorted deterministically")
    func issuesSorted() {
        let model = makeModel()
        let a = addEntity("Alpha", to: model)
        let b = addEntity("Beta", to: model)
        for (entity, name) in [(a, "z"), (a, "a"), (b, "m")] {
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = .stringAttributeType
            attribute.isOptional = false
            entity.properties.append(attribute)
        }
        let issues = CloudKitReadiness.audit(model)
        #expect(issues.map { "\($0.entity)/\($0.detail)" } == ["Alpha/a", "Alpha/z", "Beta/m"])
    }

    // MARK: - Helpers

    private func makeModel() -> NSManagedObjectModel {
        NSManagedObjectModel()
    }

    private func addEntity(_ name: String, to model: NSManagedObjectModel) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.managedObjectClassName = "NSManagedObject"
        entity.properties = []
        model.entities.append(entity)
        return entity
    }

    private func relationship(
        name: String,
        destination: NSEntityDescription,
        optional: Bool
    ) -> NSRelationshipDescription {
        let relationship = NSRelationshipDescription()
        relationship.name = name
        relationship.destinationEntity = destination
        relationship.minCount = 0
        relationship.maxCount = 0
        relationship.isOptional = optional
        relationship.deleteRule = .nullifyDeleteRule
        return relationship
    }
}

@Suite("Sync status")
struct SyncStatusTests {
    @Test("available means data can leave the device")
    func available() {
        #expect(SyncStatus.available.isLocalOnly == false)
        #expect(SyncStatus.available.userMessage == "iCloud 可用")
    }

    @Test("every other state is local-only with a calm label")
    func localOnlyStates() {
        for status: SyncStatus in [.noAccount, .restricted, .unavailable("no entitlement"), .unknown] {
            #expect(status.isLocalOnly, "\(status)")
            #expect(!status.userMessage.isEmpty)
        }
        #expect(SyncStatus.noAccount.userMessage.contains("本地模式"))
        #expect(SyncStatus.unavailable("x").userMessage.contains("本地模式"))
    }
}
