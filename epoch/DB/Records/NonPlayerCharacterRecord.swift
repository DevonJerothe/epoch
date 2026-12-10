import Foundation
import GRDB

nonisolated struct NonPlayerCharacterRecord: EpochRecord {
    static let databaseTableName = "non_player_character"

    static let statusEffects = hasMany(StatusEffectRecord.self, using: ForeignKey(["nonPlayerCharacterId"], to: ["id"])).forKey("statusEffects")
    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let location = belongsTo(LocationRecord.self, using: ForeignKey(["locationId"], to: ["id"]))
    static let inventory = hasMany(PlayerInventoryRecord.self, using: ForeignKey(["nonPlayerCharacterId"], to: ["id"])).forKey("inventory")
    static let quests = hasMany(QuestRecord.self, using: ForeignKey(["giverId"], to: ["id"])).forKey("quests")
    static let aliases = hasMany(EntityAliasRecord.self, using: ForeignKey(["nonPlayerCharacterId"], to: ["id"])).forKey("aliases")

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var name: String
    var description: String = ""
    var role: String = ""
    var disposition: NPCDisposition = .neutral
    var attributes: [String: Int] = [:]
    var isAlive: Bool = true
    var health: Int = 100
    var maxHealth: Int = 100
    /// A merchant's stock is its inventory.
    var isMerchant: Bool = false
    /// Multiplies item value for this merchant's prices.
    var priceModifier: Double = 1
    var locationId: UUID? = nil
    var image: Data? = nil
    var lifecycle: EntityLifecycle = .tracked
    var origin: EntityOrigin = .authored

    /// The v1 definition. Frozen: `v2_turn_orchestration` replaces this table through `migrateV2`.
    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("name", .text).notNull()
            t.column("description", .text).notNull()
                .defaults(to: "")
            t.column("role", .text).notNull()
                .defaults(to: "")
            t.column("disposition", .text).notNull()
                .defaults(to: "neutral")
            t.column("attributes", .text).notNull()
                .check { Database.jsonIsValid($0) && Database.jsonType($0) == "object" }
                .defaults(to: "{}")
            t.column("isAlive", .boolean).notNull()
                .check { [0, 1].contains($0) }
                .defaults(to: true)
            t.column("locationId", .text)
            t.column("image", .blob)
            t.uniqueKey(["storyId", "id"])
            t.foreignKey(
                ["locationId"],
                references: LocationRecord.databaseTableName,
                columns: ["id"],
                onDelete: .setNull
            )
            t.foreignKey(
                ["storyId", "locationId"],
                references: LocationRecord.databaseTableName,
                columns: ["storyId", "id"]
            )
        }

        try db.create(index: "non_player_character_storyId", on: databaseTableName, columns: ["storyId"])
        try db.create(index: "non_player_character_locationId", on: databaseTableName, columns: ["locationId"])
    }

    /// v2 makes `disposition` an enum and adds health, merchant pricing, `lifecycle`, and `origin`.
    /// SQLite cannot add a CHECK constraint to an existing column, so the table is rebuilt with its
    /// rows; a v1 disposition outside the enum becomes `neutral`.
    static func migrateV2(_ db: Database) throws {
        let dispositions = ["hostile", "unfriendly", "neutral", "friendly", "allied"]
        try DatabaseMigrations.rebuild(
            databaseTableName,
            in: db,
            copying: [
                "id", "createdAt", "updatedAt", "storyId", "name", "description", "role", "disposition",
                "attributes", "isAlive", "locationId", "image"
            ],
            converting: [
                "disposition": DatabaseMigrations.enumValue(of: "disposition", allowed: dispositions, fallback: "neutral")
            ]
        ) { table in
            try db.create(table: table) { t in
                t.column("id", .text).primaryKey().notNull()
                t.column("createdAt", .datetime).notNull()
                    .defaults(sql: "CURRENT_TIMESTAMP")
                t.column("updatedAt", .datetime).notNull()
                    .defaults(sql: "CURRENT_TIMESTAMP")
                t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
                t.column("name", .text).notNull()
                t.column("description", .text).notNull()
                    .defaults(to: "")
                t.column("role", .text).notNull()
                    .defaults(to: "")
                t.column("disposition", .text).notNull()
                    .check { dispositions.contains($0) }
                    .defaults(to: "neutral")
                t.column("attributes", .text).notNull()
                    .check { Database.jsonIsValid($0) && Database.jsonType($0) == "object" }
                    .defaults(to: "{}")
                t.column("isAlive", .boolean).notNull()
                    .check { [0, 1].contains($0) }
                    .defaults(to: true)
                t.column("health", .integer).notNull()
                    .check { $0 >= 0 && $0 <= Column("maxHealth") }
                    .defaults(to: 100)
                t.column("maxHealth", .integer).notNull()
                    .check { $0 > 0 }
                    .defaults(to: 100)
                t.column("isMerchant", .boolean).notNull()
                    .check { [0, 1].contains($0) }
                    .defaults(to: false)
                t.column("priceModifier", .double).notNull()
                    .check { $0 > 0 }
                    .defaults(to: 1)
                t.column("locationId", .text)
                t.column("image", .blob)
                t.column("lifecycle", .text).notNull()
                    .check { ["tracked", "persistent"].contains($0) }
                    .defaults(to: "tracked")
                t.column("origin", .text).notNull()
                    .check { ["authored", "introduced"].contains($0) }
                    .defaults(to: "authored")
                t.uniqueKey(["storyId", "id"])
                t.foreignKey(["locationId"], references: LocationRecord.databaseTableName, columns: ["id"], onDelete: .setNull)
                t.foreignKey(["storyId", "locationId"], references: LocationRecord.databaseTableName, columns: ["storyId", "id"])
            }
        }

        try db.create(index: "non_player_character_storyId", on: databaseTableName, columns: ["storyId"])
        try db.create(index: "non_player_character_locationId", on: databaseTableName, columns: ["locationId"])
    }
}
