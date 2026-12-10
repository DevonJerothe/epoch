import Foundation

nonisolated enum TurnActionStatus: String, Codable, Hashable, Sendable {
    /// Dispatched, with no result yet.
    case pending
    case applied
    /// A real outcome that failed, such as a missed attack. Commits its costs and events.
    case resolvedFailure = "resolved_failure"
    /// Changed no world state, such as `INVALID_TARGET`.
    case rejected
    /// Not run because an earlier step in the batch was not applied.
    case skipped
}

nonisolated struct TurnActionModel: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var turnId: UUID
    var stepIndex: Int
    var providerCallId: String? = nil
    var toolName: String
    var arguments: String = "{}"
    var status: TurnActionStatus = .pending
    var resultCode: String? = nil
    var result: String? = nil
}

extension TurnActionModel {
    nonisolated init(record: TurnActionRecord) {
        self.id = record.id
        self.createdAt = record.createdAt
        self.updatedAt = record.updatedAt
        self.storyId = record.storyId
        self.turnId = record.turnId
        self.stepIndex = record.stepIndex
        self.providerCallId = record.providerCallId
        self.toolName = record.toolName
        self.arguments = record.arguments
        self.status = record.status
        self.resultCode = record.resultCode
        self.result = record.result
    }

    nonisolated var record: TurnActionRecord {
        TurnActionRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            storyId: storyId,
            turnId: turnId,
            stepIndex: stepIndex,
            providerCallId: providerCallId,
            toolName: toolName,
            arguments: arguments,
            status: status,
            resultCode: resultCode,
            result: result
        )
    }
}
