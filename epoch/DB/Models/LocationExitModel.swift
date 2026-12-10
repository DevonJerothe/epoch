import Foundation

nonisolated struct LocationExitModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var fromLocationId: UUID
    var toLocationId: UUID
    var name: String
    var description: String = ""
    var isLocked: Bool = false
    var isHidden: Bool = false
}

extension LocationExitModel {
    nonisolated init(record: LocationExitRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.fromLocationId = record.fromLocationId
        self.toLocationId = record.toLocationId
        self.name = record.name
        self.description = record.description
        self.isLocked = record.isLocked
        self.isHidden = record.isHidden
    }

    nonisolated var record: LocationExitRecord {
        LocationExitRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            fromLocationId: fromLocationId,
            toLocationId: toLocationId,
            name: name,
            description: description,
            isLocked: isLocked,
            isHidden: isHidden
        )
    }
}
