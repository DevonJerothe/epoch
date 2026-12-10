import Foundation
import GRDB

/// The durable record of something that happened, including rolls and scored difficulty,
/// so replaying a completed action never re-rolls or re-scores it.
nonisolated struct GameEventRecord: EpochRecord {
    static let databaseTableName = "game_event"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let turn = belongsTo(TurnRecord.self, using: ForeignKey(["turnId"], to: ["id"]))
    static let turnAction = belongsTo(TurnActionRecord.self, using: ForeignKey(["turnActionId"], to: ["id"]))

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var turnId: UUID? = nil
    var turnActionId: UUID? = nil
    /// Unique per story, in commit order.
    var sequence: Int
    var type: String
    /// JSON object of the event's typed payload.
    var payload: String = "{}"
    var visibility: GameEventVisibility = .player

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("turnId", .text)
            t.column("turnActionId", .text)
            t.column("sequence", .integer).notNull()
                .check { $0 >= 1 }
            t.column("type", .text).notNull()
            t.column("payload", .text).notNull()
                .check { Database.jsonIsValid($0) && Database.jsonType($0) == "object" }
                .defaults(to: "{}")
            t.column("visibility", .text).notNull()
                .check { ["player", "hidden"].contains($0) }
                .defaults(to: "player")
            t.uniqueKey(["storyId", "id"])
            t.uniqueKey(["storyId", "sequence"])
            t.foreignKey(["turnId"], references: TurnRecord.databaseTableName, columns: ["id"], onDelete: .setNull)
            t.foreignKey(["storyId", "turnId"], references: TurnRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["turnActionId"], references: TurnActionRecord.databaseTableName, columns: ["id"], onDelete: .setNull)
            t.foreignKey(["storyId", "turnActionId"], references: TurnActionRecord.databaseTableName, columns: ["storyId", "id"])
            t.check(sql: "length(trim(type)) > 0")
        }

        try db.create(index: "game_event_turnId", on: databaseTableName, columns: ["turnId"])
        try db.create(index: "game_event_turnActionId", on: databaseTableName, columns: ["turnActionId"])
    }
}
