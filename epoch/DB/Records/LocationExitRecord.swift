import Foundation
import GRDB

/// A one-way passage between two locations. A two-way passage is two rows.
nonisolated struct LocationExitRecord: EpochRecord {
    static let databaseTableName = "location_exit"

    static let story = belongsTo(StoryRecord.self, using: ForeignKey(["storyId"], to: ["id"]))
    static let fromLocation = belongsTo(LocationRecord.self, key: "fromLocation", using: ForeignKey(["fromLocationId"], to: ["id"]))
    static let toLocation = belongsTo(LocationRecord.self, key: "toLocation", using: ForeignKey(["toLocationId"], to: ["id"]))

    var id: UUID = UUID()
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var storyId: UUID
    var fromLocationId: UUID
    var toLocationId: UUID
    var name: String
    var description: String = ""
    var isLocked: Bool = false
    var isHidden: Bool = false

    static func migrateTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.column("id", .text).primaryKey().notNull()
            t.column("createdAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("updatedAt", .datetime).notNull()
                .defaults(sql: "CURRENT_TIMESTAMP")
            t.column("storyId", .text).notNull().references(StoryRecord.databaseTableName, onDelete: .cascade)
            t.column("fromLocationId", .text).notNull()
            t.column("toLocationId", .text).notNull()
            t.column("name", .text).notNull()
            t.column("description", .text).notNull()
                .defaults(to: "")
            t.column("isLocked", .boolean).notNull()
                .check { [0, 1].contains($0) }
                .defaults(to: false)
            t.column("isHidden", .boolean).notNull()
                .check { [0, 1].contains($0) }
                .defaults(to: false)
            t.uniqueKey(["storyId", "id"])
            t.uniqueKey(["fromLocationId", "name"])
            t.foreignKey(["fromLocationId"], references: LocationRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "fromLocationId"], references: LocationRecord.databaseTableName, columns: ["storyId", "id"])
            t.foreignKey(["toLocationId"], references: LocationRecord.databaseTableName, columns: ["id"], onDelete: .cascade)
            t.foreignKey(["storyId", "toLocationId"], references: LocationRecord.databaseTableName, columns: ["storyId", "id"])
            t.check(Column("fromLocationId") != Column("toLocationId"))
        }

        try db.create(index: "location_exit_storyId", on: databaseTableName, columns: ["storyId"])
        try db.create(index: "location_exit_toLocationId", on: databaseTableName, columns: ["toLocationId"])
    }
}
