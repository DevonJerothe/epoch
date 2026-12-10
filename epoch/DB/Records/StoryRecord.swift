import Foundation
import GRDB

nonisolated struct StoryRecord: EpochRecord {
    static let databaseTableName = "story"

    static let statusEffects = hasMany(StatusEffectRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("statusEffects")
    static let storyMessages = hasMany(StoryMessageRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("storyMessages")
    static let playerCharacters = hasMany(PlayerCharacterRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("playerCharacters")
    static let items = hasMany(ItemRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("items")
    static let nonPlayerCharacters = hasMany(NonPlayerCharacterRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("nonPlayerCharacters")
    static let locations = hasMany(LocationRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("locations")
    static let quests = hasMany(QuestRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("quests")
    static let loreItems = hasMany(LoreItemRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("loreItems")
    static let turns = hasMany(TurnRecord.self, using: ForeignKey(["storyId"], to: ["id"])).forKey("turns")

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var title: String
    var description: String = ""
    var tags: [String] = []
    var image: Data? = nil
    /// Incremented by the engine with every committed mutation.
    var revision: Int = 0
    /// The last assigned turn number.
    var turnCount: Int = 0

    /// The v1 definition. Frozen: `v2_turn_orchestration` adds columns through `migrateV2`.
    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("title", .text).notNull()
            t.column("description", .text).notNull()
                .defaults(to: "")
            t.column("tags", .text).notNull()
                .check { Database.jsonIsValid($0) && Database.jsonType($0) == "array" }
                .defaults(to: "[]")
            t.column("image", .blob)
        }
    }

    static func migrateV2(_ db: Database) throws {
        try db.alter(table: databaseTableName) { t in
            t.add(column: "revision", .integer).notNull()
                .check { $0 >= 0 }
                .defaults(to: 0)
            t.add(column: "turnCount", .integer).notNull()
                .check { $0 >= 0 }
                .defaults(to: 0)
        }
    }
}
