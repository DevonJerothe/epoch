import Foundation
import GRDB

/// Another name for exactly one NPC, item, world object, or location, such as "the keeper" for Ilya.
///
/// **What it is:** a player-facing name, not an ID. An entity can have many aliases, and two entities
/// can share one (two NPCs can both be "the guard"), so an alias alone never identifies an entity.
///
/// **What it's for:**
/// 1. Reference resolution. The manifest lists aliases next to each entity, so when the player says
///    "I ask the keeper for a drink" the model can bind it to `npc_7` without a `find_entity` call.
///    When an alias fits two candidates for a consequential action, the model asks which one.
/// 2. Duplicate prevention. Before `introduce_entity` creates an entity, the engine checks the new name
///    against every name and `normalizedAlias` in the story and returns `NAME_COLLISION` on a match,
///    so a known character is never created twice.
/// 3. Search. `find_entity` and `search_world` match against aliases.
///
/// Not to be confused with `EntityHandle`: the alias tells the model *who* the player means; the
/// handle (`npc_7`) is the ID the model then puts in its tool call.
/// See `docs/turn-orchestration-plan.md` §3 and `docs/database.md`.
nonisolated struct EntityAliasRecord: EpochRecord {
    static let databaseTableName = "entity_alias"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let nonPlayerCharacter = belongsTo(NonPlayerCharacterRecord.self, using: ForeignKey(["nonPlayerCharacterId"], to: ["id"]))
    static let item = belongsTo(ItemRecord.self, using: ForeignKey(["itemId"], to: ["id"]))
    static let worldObject = belongsTo(WorldObjectRecord.self, using: ForeignKey(["worldObjectId"], to: ["id"]))
    static let location = belongsTo(LocationRecord.self, using: ForeignKey(["locationId"], to: ["id"]))

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var nonPlayerCharacterId: UUID? = nil
    var itemId: UUID? = nil
    var worldObjectId: UUID? = nil
    var locationId: UUID? = nil
    var alias: String
    /// `normalize(alias)`, used for matching and name-collision checks.
    var normalizedAlias: String

    /// Folds case, diacritics, and width, and collapses whitespace, so "The  Kéeper" matches "the keeper".
    /// Use the same function on names before comparing them with stored aliases.
    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("nonPlayerCharacterId", .text)
            t.column("itemId", .text)
            t.column("worldObjectId", .text)
            t.column("locationId", .text)
            t.column("alias", .text).notNull()
            t.column("normalizedAlias", .text).notNull()
            t.uniqueKey(["storyId", "id"])
            t.foreignKey(["nonPlayerCharacterId"], references: NonPlayerCharacterRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "nonPlayerCharacterId"], references: NonPlayerCharacterRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["itemId"], references: ItemRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "itemId"], references: ItemRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["worldObjectId"], references: WorldObjectRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "worldObjectId"], references: WorldObjectRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["locationId"], references: LocationRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "locationId"], references: LocationRecord.databaseTableName, columns: ["storyId", "id"])
            t.check(sql: "length(trim(normalizedAlias)) > 0")
            t.check(sql: """
                (nonPlayerCharacterId IS NOT NULL) + (itemId IS NOT NULL)
                + (worldObjectId IS NOT NULL) + (locationId IS NOT NULL) = 1
                """)
            t.uniqueKey(["nonPlayerCharacterId", "normalizedAlias"])
            t.uniqueKey(["itemId", "normalizedAlias"])
            t.uniqueKey(["worldObjectId", "normalizedAlias"])
            t.uniqueKey(["locationId", "normalizedAlias"])
        }

        // The per-owner unique keys also index each owner column.
        try db.create(index: "entity_alias_story_normalizedAlias", on: databaseTableName, columns: ["storyId", "normalizedAlias"])
    }
}
