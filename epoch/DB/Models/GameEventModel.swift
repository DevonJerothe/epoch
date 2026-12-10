import Foundation

nonisolated enum GameEventVisibility: String, Codable, Hashable, Sendable {
    /// The player may see it, and it may appear in the outcome summary.
    case player
    /// Engine-only, such as a hidden roll.
    case hidden
}

nonisolated struct GameEventModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var turnId: UUID? = nil
    var turnActionId: UUID? = nil
    var sequence: Int
    var type: String
    var payload: String = "{}"
    var visibility: GameEventVisibility = .player
}

extension GameEventModel {
    nonisolated init(record: GameEventRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.turnId = record.turnId
        self.turnActionId = record.turnActionId
        self.sequence = record.sequence
        self.type = record.type
        self.payload = record.payload
        self.visibility = record.visibility
    }

    nonisolated var record: GameEventRecord {
        GameEventRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            turnId: turnId,
            turnActionId: turnActionId,
            sequence: sequence,
            type: type,
            payload: payload,
            visibility: visibility
        )
    }
}
