import Foundation
import GRDB

nonisolated struct ItemRecord: EpochRecord {
    static let databaseTableName = "item"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let inventory = hasMany(PlayerInventoryRecord.self, using: ForeignKey(["itemId"], to: ["id"])).forKey("inventory")
    static let aliases = hasMany(EntityAliasRecord.self, using: ForeignKey(["itemId"], to: ["id"])).forKey("aliases")

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var name: String
    var description: String = ""
    var category: ItemCategory = .miscellaneous
    var rarity: ItemRarity = .common
    var value: Int = 0
    var weight: Double = 0
    var isConsumable: Bool = false
    var effects: [String: Int] = [:]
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
            t.column("category", .text).notNull()
                .defaults(to: "miscellaneous")
            t.column("rarity", .text).notNull()
                .defaults(to: "common")
            t.column("value", .integer).notNull()
                .check { $0 >= 0 }
                .defaults(to: 0)
            t.column("weight", .double).notNull()
                .check { $0 >= 0 }
                .defaults(to: 0)
            t.column("isConsumable", .boolean).notNull()
                .check { [0, 1].contains($0) }
                .defaults(to: false)
            t.column("effects", .text).notNull()
                .check { Database.jsonIsValid($0) && Database.jsonType($0) == "object" }
                .defaults(to: "{}")
            t.column("image", .blob)
            t.uniqueKey(["storyId", "id"])
        }

        try db.create(index: "item_storyId", on: databaseTableName, columns: ["storyId"])
    }

    /// v2 makes `category` and `rarity` enums and adds `lifecycle` and `origin`. SQLite cannot add
    /// a CHECK constraint to an existing column, so the table is rebuilt with its rows; a v1 value
    /// outside the enum becomes `miscellaneous` or `common`.
    static func migrateV2(_ db: Database) throws {
        let categories = ["weapon", "armor", "accessory", "consumable", "tool", "key", "treasure", "material", "quest", "miscellaneous"]
        let rarities = ["common", "uncommon", "rare", "epic", "legendary"]
        try DatabaseMigrations.rebuild(
            databaseTableName,
            in: db,
            copying: [
                "id", "createdAt", "updatedAt", "storyId", "name", "description", "category", "rarity",
                "value", "weight", "isConsumable", "effects", "image"
            ],
            converting: [
                "category": DatabaseMigrations.enumValue(of: "category", allowed: categories, fallback: "miscellaneous"),
                "rarity": DatabaseMigrations.enumValue(of: "rarity", allowed: rarities, fallback: "common")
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
                t.column("category", .text).notNull()
                    .check { categories.contains($0) }
                    .defaults(to: "miscellaneous")
                t.column("rarity", .text).notNull()
                    .check { rarities.contains($0) }
                    .defaults(to: "common")
                t.column("value", .integer).notNull()
                    .check { $0 >= 0 }
                    .defaults(to: 0)
                t.column("weight", .double).notNull()
                    .check { $0 >= 0 }
                    .defaults(to: 0)
                t.column("isConsumable", .boolean).notNull()
                    .check { [0, 1].contains($0) }
                    .defaults(to: false)
                t.column("effects", .text).notNull()
                    .check { Database.jsonIsValid($0) && Database.jsonType($0) == "object" }
                    .defaults(to: "{}")
                t.column("image", .blob)
                t.column("lifecycle", .text).notNull()
                    .check { ["tracked", "persistent"].contains($0) }
                    .defaults(to: "tracked")
                t.column("origin", .text).notNull()
                    .check { ["authored", "introduced"].contains($0) }
                    .defaults(to: "authored")
                t.uniqueKey(["storyId", "id"])
            }
        }

        try db.create(index: "item_storyId", on: databaseTableName, columns: ["storyId"])
    }
}
