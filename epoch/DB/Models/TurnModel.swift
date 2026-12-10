import Foundation

nonisolated enum TurnStatus: String, Codable, Hashable, Sendable {
    case running
    case closed
    case failed
}

nonisolated struct TurnModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var number: Int
    var playerMessageId: UUID? = nil
    var botMessageId: UUID? = nil
    var status: TurnStatus = .running
    var stepCount: Int = 0
    var closedAt: Date? = nil
}

extension TurnModel {
    nonisolated init(record: TurnRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.number = record.number
        self.playerMessageId = record.playerMessageId
        self.botMessageId = record.botMessageId
        self.status = record.status
        self.stepCount = record.stepCount
        self.closedAt = record.closedAt
    }

    nonisolated var record: TurnRecord {
        TurnRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            number: number,
            playerMessageId: playerMessageId,
            botMessageId: botMessageId,
            status: status,
            stepCount: stepCount,
            closedAt: closedAt
        )
    }
}
