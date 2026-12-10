import Foundation
import GRDB

/// One player turn: ties the player's message and the narration to the actions and events it produced.
nonisolated struct TurnRecord: EpochRecord {
    static let databaseTableName = "turn"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let playerMessage = belongsTo(StoryMessageRecord.self, key: "playerMessage", using: ForeignKey(["playerMessageId"], to: ["id"]))
    static let botMessage = belongsTo(StoryMessageRecord.self, key: "botMessage", using: ForeignKey(["botMessageId"], to: ["id"]))
    static let actions = hasMany(TurnActionRecord.self, using: ForeignKey(["turnId"], to: ["id"])).forKey("actions")
    static let events = hasMany(GameEventRecord.self, using: ForeignKey(["turnId"], to: ["id"])).forKey("events")

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    /// Unique per story, starting at 1. The engine takes it from `story.turnCount`.
    var number: Int
    var playerMessageId: UUID? = nil
    var botMessageId: UUID? = nil
    var status: TurnStatus = .running
    var stepCount: Int = 0
    var closedAt: Date? = nil

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("number", .integer).notNull()
                .check { $0 >= 1 }
            t.column("playerMessageId", .text)
            t.column("botMessageId", .text)
            t.column("status", .text).notNull()
                .check { ["running", "closed", "failed"].contains($0) }
                .defaults(to: "running")
            t.column("stepCount", .integer).notNull()
                .check { $0 >= 0 }
                .defaults(to: 0)
            t.column("closedAt", .datetime)
            t.uniqueKey(["storyId", "id"])
            t.uniqueKey(["storyId", "number"])
            t.foreignKey(["playerMessageId"], references: StoryMessageRecord.databaseTableName, columns: ["id"], onDelete: .setNull)
            t.foreignKey(["storyId", "playerMessageId"], references: StoryMessageRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["botMessageId"], references: StoryMessageRecord.databaseTableName, columns: ["id"], onDelete: .setNull)
            t.foreignKey(["storyId", "botMessageId"], references: StoryMessageRecord.databaseTableName, columns: ["storyId", "id"])
        }

        try db.create(index: "turn_playerMessageId", on: databaseTableName, columns: ["playerMessageId"])
        try db.create(index: "turn_botMessageId", on: databaseTableName, columns: ["botMessageId"])
        try db.create(
            index: "turn_one_running_per_story",
            on: databaseTableName,
            columns: ["storyId"],
            unique: true,
            condition: Column("status") == "running"
        )
    }
}
