import Foundation

/// Another name for an entity. See `EntityAliasRecord` for what aliases are used for.
/// Set exactly one owner. The record stores `EntityAliasRecord.normalize(alias)` for matching.
nonisolated struct EntityAliasModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var nonPlayerCharacterId: UUID? = nil
    var itemId: UUID? = nil
    var worldObjectId: UUID? = nil
    var locationId: UUID? = nil
    var alias: String
}

extension EntityAliasModel {
    nonisolated init(record: EntityAliasRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.nonPlayerCharacterId = record.nonPlayerCharacterId
        self.itemId = record.itemId
        self.worldObjectId = record.worldObjectId
        self.locationId = record.locationId
        self.alias = record.alias
    }

    nonisolated var record: EntityAliasRecord {
        EntityAliasRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            nonPlayerCharacterId: nonPlayerCharacterId,
            itemId: itemId,
            worldObjectId: worldObjectId,
            locationId: locationId,
            alias: alias,
            normalizedAlias: EntityAliasRecord.normalize(alias)
        )
    }
}
