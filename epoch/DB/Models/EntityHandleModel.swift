import Foundation

/// A stored handle row. See `EntityHandle` for what handles are and why the model uses them.
/// Assign handles with `EntityHandleRecord.assign`, not by saving a model, so numbers stay sequential.
nonisolated struct EntityHandleModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var kind: EntityHandleKind
    var number: Int
    var recordId: UUID

    var handle: EntityHandle { EntityHandle(kind: kind, number: number) }
}

extension EntityHandleModel {
    nonisolated init(record: EntityHandleRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.kind = record.kind
        self.number = record.number
        self.recordId = record.recordId
    }

    nonisolated var record: EntityHandleRecord {
        EntityHandleRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            kind: kind,
            number: number,
            recordId: recordId
        )
    }
}
