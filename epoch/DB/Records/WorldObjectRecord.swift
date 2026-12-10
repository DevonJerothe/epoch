import Foundation
import GRDB

/// An interactable thing in a location, such as a door, chest, table, or lever.
nonisolated struct WorldObjectRecord: EpochRecord {
    static let databaseTableName = "world_object"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let location = belongsTo(LocationRecord.self, using: ForeignKey(["locationId"], to: ["id"]))
    static let keyItem = belongsTo(ItemRecord.self, using: ForeignKey(["keyItemId"], to: ["id"]))
    static let contents = hasMany(PlayerInventoryRecord.self, using: ForeignKey(["containerObjectId"], to: ["id"])).forKey("contents")
    static let aliases = hasMany(EntityAliasRecord.self, using: ForeignKey(["worldObjectId"], to: ["id"])).forKey("aliases")

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var locationId: UUID
    var name: String
    var description: String = ""
    var kind: WorldObjectKind = .feature
    var state: WorldObjectState = .normal
    var isLocked: Bool = false
    var keyItemId: UUID? = nil
    var isHidden: Bool = false
    /// The rule-owned template the object was built from, if any.
    var template: String = ""
    var lifecycle: EntityLifecycle = .tracked
    var origin: EntityOrigin = .authored

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("locationId", .text).notNull()
            t.column("name", .text).notNull()
            t.column("description", .text).notNull()
                .defaults(to: "")
            t.column("kind", .text).notNull()
                .check { ["door", "container", "surface", "mechanism", "feature"].contains($0) }
                .defaults(to: "feature")
            t.column("state", .text).notNull()
                .check { ["normal", "open", "closed", "active", "inactive", "broken"].contains($0) }
                .defaults(to: "normal")
            t.column("isLocked", .boolean).notNull()
                .check { [0, 1].contains($0) }
                .defaults(to: false)
            t.column("keyItemId", .text)
            t.column("isHidden", .boolean).notNull()
                .check { [0, 1].contains($0) }
                .defaults(to: false)
            t.column("template", .text).notNull()
                .defaults(to: "")
            t.column("lifecycle", .text).notNull()
                .check { ["tracked", "persistent"].contains($0) }
                .defaults(to: "tracked")
            t.column("origin", .text).notNull()
                .check { ["authored", "introduced"].contains($0) }
                .defaults(to: "authored")
            t.uniqueKey(["storyId", "id"])
            t.foreignKey(["locationId"], references: LocationRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "locationId"], references: LocationRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["keyItemId"], references: ItemRecord.databaseTableName, columns: ["id"], onDelete: .setNull)
            t.foreignKey(["storyId", "keyItemId"], references: ItemRecord.databaseTableName, columns: ["storyId", "id"])
        }

        try db.create(index: "world_object_storyId", on: databaseTableName, columns: ["storyId"])
        try db.create(index: "world_object_locationId", on: databaseTableName, columns: ["locationId"])
        try db.create(index: "world_object_keyItemId", on: databaseTableName, columns: ["keyItemId"])
    }
}
