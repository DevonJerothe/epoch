import Foundation

nonisolated enum EncounterStatus: String, Codable, Hashable, Sendable {
    case active
    case resolved
}

nonisolated struct EncounterModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var locationId: UUID? = nil
    var status: EncounterStatus = .active
    var round: Int = 1
    var turnPosition: Int = 0
}

extension EncounterModel {
    nonisolated init(record: EncounterRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.locationId = record.locationId
        self.status = record.status
        self.round = record.round
        self.turnPosition = record.turnPosition
    }

    nonisolated var record: EncounterRecord {
        EncounterRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            locationId: locationId,
            status: status,
            round: round,
            turnPosition: turnPosition
        )
    }
}
