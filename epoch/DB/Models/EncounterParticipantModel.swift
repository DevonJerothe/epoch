import Foundation

nonisolated enum EncounterSide: String, Codable, Hashable, Sendable {
    case ally
    case enemy
    case neutral
}

nonisolated enum EncounterParticipantStatus: String, Codable, Hashable, Sendable {
    case active
    case fled
    case defeated
}

/// Set exactly one of `playerCharacterId` and `nonPlayerCharacterId`.
nonisolated struct EncounterParticipantModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var encounterId: UUID
    var playerCharacterId: UUID? = nil
    var nonPlayerCharacterId: UUID? = nil
    var side: EncounterSide
    var status: EncounterParticipantStatus = .active
    var initiative: Int = 0
    var turnPosition: Int
}

extension EncounterParticipantModel {
    nonisolated init(record: EncounterParticipantRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.encounterId = record.encounterId
        self.playerCharacterId = record.playerCharacterId
        self.nonPlayerCharacterId = record.nonPlayerCharacterId
        self.side = record.side
        self.status = record.status
        self.initiative = record.initiative
        self.turnPosition = record.turnPosition
    }

    nonisolated var record: EncounterParticipantRecord {
        EncounterParticipantRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            encounterId: encounterId,
            playerCharacterId: playerCharacterId,
            nonPlayerCharacterId: nonPlayerCharacterId,
            side: side,
            status: status,
            initiative: initiative,
            turnPosition: turnPosition
        )
    }
}
