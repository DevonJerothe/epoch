import Foundation
import GRDB

/// The receipt for one dispatched tool call. Written `pending` before the engine transaction,
/// and completed inside it with the state change and events.
nonisolated struct TurnActionRecord: EpochRecord {
    static let databaseTableName = "turn_action"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let turn = belongsTo(TurnRecord.self, using: ForeignKey(["turnId"], to: ["id"]))
    static let events = hasMany(GameEventRecord.self, using: ForeignKey(["turnActionId"], to: ["id"])).forKey("events")

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var turnId: UUID
    var stepIndex: Int
    var providerCallId: String? = nil
    var toolName: String
    /// Canonical JSON object of the decoded command's arguments.
    var arguments: String = "{}"
    var status: TurnActionStatus = .pending
    /// A machine-readable code such as `ITEM_NOT_EQUIPPED`, when the result has one.
    var resultCode: String? = nil
    /// JSON object of the result returned to the model. Nil exactly while `pending`.
    var result: String? = nil

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("turnId", .text).notNull()
            t.column("stepIndex", .integer).notNull()
                .check { $0 >= 0 }
            t.column("providerCallId", .text)
            t.column("toolName", .text).notNull()
            t.column("arguments", .text).notNull()
                .check { Database.jsonIsValid($0) && Database.jsonType($0) == "object" }
                .defaults(to: "{}")
            t.column("status", .text).notNull()
                .check { ["pending", "applied", "resolved_failure", "rejected", "skipped"].contains($0) }
                .defaults(to: "pending")
            t.column("resultCode", .text)
            t.column("result", .text)
                .check { $0 == nil || (Database.jsonIsValid($0) && Database.jsonType($0) == "object") }
            t.uniqueKey(["storyId", "id"])
            t.uniqueKey(["turnId", "stepIndex"])
            t.foreignKey(["turnId"], references: TurnRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "turnId"], references: TurnRecord.databaseTableName, columns: ["storyId", "id"])
            t.check(sql: "length(trim(toolName)) > 0")
            t.check(sql: "(status = 'pending') = (result IS NULL)")
        }

        try db.create(index: "turn_action_storyId", on: databaseTableName, columns: ["storyId"])
    }
}
